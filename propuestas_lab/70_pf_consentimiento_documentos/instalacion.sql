BEGIN;
SET LOCAL lock_timeout='5s';

CREATE TABLE swl_private.pf_document_consent (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id uuid NOT NULL REFERENCES public.teams(id),
  player_id uuid NOT NULL REFERENCES public.players(id),
  manager_id uuid NOT NULL REFERENCES auth.users(id),
  scope text NOT NULL CHECK(scope IN ('capture','export')),
  evidence_reference text NOT NULL CHECK(char_length(evidence_reference) BETWEEN 8 AND 120),
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  CHECK(expires_at>created_at AND expires_at<=created_at+interval '90 days')
);
CREATE TABLE swl_private.pf_team_document (
  team_id uuid NOT NULL REFERENCES public.teams(id),
  player_id uuid NOT NULL REFERENCES public.players(id),
  consent_id uuid NOT NULL REFERENCES swl_private.pf_document_consent(id),
  kind text NOT NULL CHECK(kind IN ('cedula','pasaporte','otro')),
  encrypted_number bytea NOT NULL,
  PRIMARY KEY(team_id,player_id)
);
CREATE TABLE swl_private.pf_document_access (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  grant_id uuid NOT NULL REFERENCES swl_private.pf_document_consent(id),
  access_at timestamptz NOT NULL DEFAULT now(),
  action text NOT NULL CHECK(action IN ('capture','export'))
);
ALTER TABLE swl_private.pf_document_consent ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.pf_team_document ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.pf_document_access ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_document_consent,swl_private.pf_team_document,
  swl_private.pf_document_access FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_register_document_consent(
  p_team uuid,p_player uuid,p_manager uuid,p_scope text,p_reference text,p_expires timestamptz
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $grant$
DECLARE consent uuid;
BEGIN
  INSERT INTO swl_private.pf_document_consent(team_id,player_id,manager_id,scope,evidence_reference,expires_at)
    VALUES(p_team,p_player,p_manager,p_scope,btrim(p_reference),p_expires)
    RETURNING id INTO consent;
  RETURN consent;
END
$grant$;

CREATE FUNCTION public.swl_pf_revoke_document_consent(p_id uuid) RETURNS void
LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $revoke$
 UPDATE swl_private.pf_document_consent SET revoked_at=now()
 WHERE id=p_id AND revoked_at IS NULL
$revoke$;

CREATE FUNCTION public.swl_pf_team_document(
  p_team uuid,p_player uuid,p_action text,p_kind text DEFAULT NULL,p_number text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $access$
DECLARE
  actor uuid := auth.uid();
  approval uuid;
  document swl_private.pf_team_document%ROWTYPE;
  secret_key text;
  document_number text := btrim(coalesce(p_number,''));
BEGIN
  IF actor IS NULL OR public.swl_can_manage_roster(p_team) IS NOT TRUE
    OR NOT EXISTS (SELECT FROM public.rosters r WHERE r.team_id=p_team
      AND r.player_id=p_player AND r.removed_at IS NULL)
    OR p_action IS NULL OR p_action NOT IN ('capture','export')
  THEN RAISE EXCEPTION 'PF_DOCUMENT_ACCESS' USING ERRCODE='42501'; END IF;

  SELECT id INTO approval FROM swl_private.pf_document_consent c
  WHERE c.team_id=p_team AND c.player_id=p_player AND c.manager_id=actor
    AND c.scope=p_action AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
  ORDER BY c.expires_at DESC,c.id LIMIT 1 FOR SHARE;
  IF approval IS NULL THEN RAISE EXCEPTION 'PF_DOCUMENT_CONSENT' USING ERRCODE='42501'; END IF;

  SELECT decrypted_secret INTO STRICT secret_key FROM vault.decrypted_secrets
    WHERE name='swl_pf_document_key';
  IF char_length(secret_key)<32 THEN RAISE EXCEPTION 'PF_DOCUMENT_KEY_INVALID'; END IF;

  IF p_action='capture' THEN
    IF p_kind IS NULL OR p_kind NOT IN ('cedula','pasaporte','otro')
      OR document_number !~ '^[[:alnum:]][[:alnum:] -]{2,39}$'
    THEN RAISE EXCEPTION 'PF_DOCUMENT_INVALID' USING ERRCODE='22023'; END IF;
    INSERT INTO swl_private.pf_team_document(team_id,player_id,consent_id,kind,encrypted_number)
    VALUES(p_team,p_player,approval,p_kind,
      extensions.pgp_sym_encrypt(document_number,secret_key,'cipher-algo=aes256'))
    ON CONFLICT(team_id,player_id) DO UPDATE SET consent_id=EXCLUDED.consent_id,
      kind=EXCLUDED.kind,encrypted_number=EXCLUDED.encrypted_number;
    INSERT INTO swl_private.pf_document_access(grant_id,action) VALUES(approval,p_action);
    RETURN '{"registered":true}'::jsonb;
  END IF;

  SELECT d.* INTO document FROM swl_private.pf_team_document d
  JOIN swl_private.pf_document_consent c ON c.id=d.consent_id
  WHERE d.team_id=p_team AND d.player_id=p_player
    AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp() FOR SHARE OF d,c;
  IF NOT FOUND THEN RAISE EXCEPTION 'PF_DOCUMENT_CONSENT' USING ERRCODE='42501'; END IF;
  INSERT INTO swl_private.pf_document_access(grant_id,action) VALUES(approval,p_action);
  RETURN jsonb_build_object('kind',document.kind,'number',
    extensions.pgp_sym_decrypt(document.encrypted_number,secret_key));
END
$access$;

REVOKE ALL ON FUNCTION public.swl_pf_register_document_consent(uuid,uuid,uuid,text,text,timestamptz),
  public.swl_pf_revoke_document_consent(uuid),
  public.swl_pf_team_document(uuid,uuid,text,text,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_register_document_consent(uuid,uuid,uuid,text,text,timestamptz),
  public.swl_pf_revoke_document_consent(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_team_document(uuid,uuid,text,text,text) TO authenticated;
COMMIT;
