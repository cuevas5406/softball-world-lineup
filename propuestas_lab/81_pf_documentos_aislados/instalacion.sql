BEGIN;
SET LOCAL lock_timeout='5s';
DO $$ BEGIN
  IF current_user <> 'postgres' OR EXISTS (
    SELECT FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role')
      AND (rolsuper OR pg_has_role(rolname,'postgres','SET') OR pg_has_role(rolname,'postgres','USAGE'))
  ) THEN RAISE EXCEPTION 'PF_DOCUMENT_KEY_ISOLATION'; END IF;
END $$;
-- La clave solo se aprovisiona por separado, desde una sesión del custodio.
CREATE UNLOGGED TABLE swl_private.pf_document_key (
  singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
  material text NOT NULL CHECK(material ~ '^[a-f0-9]{64}$')
);
ALTER TABLE swl_private.pf_document_key ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_document_key FROM PUBLIC,anon,authenticated,service_role;

CREATE TABLE swl_private.pf_identity_document (
  player_id uuid PRIMARY KEY REFERENCES public.players(id),
  kind text NOT NULL CHECK (kind IN ('cedula','pasaporte','otro')),
  encrypted_number bytea NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  retention_id uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  withdrawn_at timestamptz
);
ALTER TABLE swl_private.pf_identity_document ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_identity_document FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_my_identity_document(
  p_action text, p_kind text DEFAULT NULL, p_number text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $doc$
DECLARE
  player uuid;
  secret_key text;
  document_number text := btrim(coalesce(p_number,''));
BEGIN
  SELECT i.player_id INTO player FROM swl_private.player_identity i
  WHERE i.account_id=auth.uid() FOR SHARE;
  IF player IS NULL THEN RAISE EXCEPTION 'PF_DOCUMENT_ACCESS' USING ERRCODE='42501'; END IF;
  CASE p_action
    WHEN 'status' THEN NULL;
    WHEN 'remove' THEN
      UPDATE swl_private.pf_identity_document d SET withdrawn_at=clock_timestamp()
      WHERE d.player_id=player AND d.withdrawn_at IS NULL;
    WHEN 'save' THEN
      PERFORM swl_private.pf_document_retention_lock();
      IF p_kind IS NULL OR p_kind NOT IN ('cedula','pasaporte','otro')
        OR document_number !~ '^[[:alnum:]][[:alnum:] -]{2,39}$'
      THEN RAISE EXCEPTION 'PF_DOCUMENT_INVALID' USING ERRCODE='22023'; END IF;
      SELECT material INTO STRICT secret_key FROM swl_private.pf_document_key;
      IF char_length(secret_key)<32 THEN RAISE EXCEPTION 'PF_DOCUMENT_KEY_INVALID'; END IF;
      INSERT INTO swl_private.pf_identity_document(player_id,kind,encrypted_number)
      VALUES(player,p_kind,extensions.pgp_sym_encrypt(document_number,secret_key,'cipher-algo=aes256'))
      ON CONFLICT(player_id) DO UPDATE SET kind=EXCLUDED.kind,
        encrypted_number=EXCLUDED.encrypted_number,updated_at=now()
      WHERE swl_private.pf_identity_document.withdrawn_at IS NULL
        AND NOT EXISTS (SELECT FROM swl_private.pf_document_hold h
          WHERE h.retention_id=swl_private.pf_identity_document.retention_id);
      IF NOT FOUND THEN RAISE EXCEPTION 'PF_DOCUMENT_RETENTION_PENDING' USING ERRCODE='55000'; END IF;
    ELSE RAISE EXCEPTION 'PF_DOCUMENT_INVALID' USING ERRCODE='22023';
  END CASE;
  RETURN coalesce((SELECT jsonb_build_object('registered',true,'kind',d.kind)
    FROM swl_private.pf_identity_document d WHERE d.player_id=player AND d.withdrawn_at IS NULL),
    '{"registered":false}'::jsonb);
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'PF_DOCUMENT_STORAGE_UNAVAILABLE';
END
$doc$;
REVOKE ALL ON FUNCTION public.swl_pf_my_identity_document(text,text,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_my_identity_document(text,text,text)
  TO authenticated;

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
  retention_id uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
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

  IF p_action='capture' THEN PERFORM swl_private.pf_document_retention_lock(); END IF;
  SELECT id INTO approval FROM swl_private.pf_document_consent c
  WHERE c.team_id=p_team AND c.player_id=p_player AND c.manager_id=actor
    AND c.scope=p_action AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
  ORDER BY c.expires_at DESC,c.id LIMIT 1 FOR SHARE;
  IF approval IS NULL THEN RAISE EXCEPTION 'PF_DOCUMENT_CONSENT' USING ERRCODE='42501'; END IF;

  SELECT material INTO secret_key FROM swl_private.pf_document_key;
  IF secret_key IS NULL THEN RAISE EXCEPTION 'PF_DOCUMENT_STORAGE_UNAVAILABLE'; END IF;
  IF char_length(secret_key)<32 THEN RAISE EXCEPTION 'PF_DOCUMENT_KEY_INVALID'; END IF;

  IF p_action='capture' THEN
    IF p_kind IS NULL OR p_kind NOT IN ('cedula','pasaporte','otro')
      OR document_number !~ '^[[:alnum:]][[:alnum:] -]{2,39}$'
    THEN RAISE EXCEPTION 'PF_DOCUMENT_INVALID' USING ERRCODE='22023'; END IF;
    INSERT INTO swl_private.pf_team_document(team_id,player_id,consent_id,kind,encrypted_number)
    VALUES(p_team,p_player,approval,p_kind,
      extensions.pgp_sym_encrypt(document_number,secret_key,'cipher-algo=aes256'))
    ON CONFLICT(team_id,player_id) DO UPDATE SET consent_id=EXCLUDED.consent_id,
      kind=EXCLUDED.kind,encrypted_number=EXCLUDED.encrypted_number
    WHERE EXISTS (SELECT FROM swl_private.pf_document_consent c
      WHERE c.id=swl_private.pf_team_document.consent_id AND c.revoked_at IS NULL
        AND c.expires_at>clock_timestamp() FOR SHARE)
      AND NOT EXISTS (SELECT FROM swl_private.pf_document_hold h
        WHERE h.retention_id=swl_private.pf_team_document.retention_id);
    IF NOT FOUND THEN RAISE EXCEPTION 'PF_DOCUMENT_RETENTION_PENDING' USING ERRCODE='55000'; END IF;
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
-- This section is incorporated in instalacion.sql. Do not apply separately.
CREATE TABLE swl_private.pf_document_hold (
  retention_id uuid NOT NULL,
  case_reference uuid NOT NULL,
  PRIMARY KEY(retention_id,case_reference)
);
CREATE TABLE swl_private.pf_document_retention_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  retention_id uuid NOT NULL,
  action text NOT NULL CHECK(action IN ('hold','release','purge')),
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE swl_private.pf_document_hold ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.pf_document_retention_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_document_hold,swl_private.pf_document_retention_audit
  FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.pf_document_retention_lock()
RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
  IF current_setting('transaction_isolation') <> 'read committed' THEN
    RAISE EXCEPTION 'PF_DOCUMENT_RETENTION_ISOLATION' USING ERRCODE='25001';
  END IF;
  PERFORM pg_advisory_xact_lock(81906, 81907);
END $$;

CREATE FUNCTION swl_private.pf_set_document_hold(
  p_retention_id uuid, p_case_reference uuid, p_active boolean
) RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
  -- Serialize hold placement and release against the purge transaction.
  PERFORM swl_private.pf_document_retention_lock();
  IF p_active IS NULL OR p_case_reference IS NULL OR p_retention_id IS NULL THEN
    RAISE EXCEPTION 'PF_DOCUMENT_HOLD_INVALID' USING ERRCODE='22023';
  END IF;
  IF p_active THEN
    IF NOT EXISTS (SELECT FROM swl_private.pf_identity_document WHERE retention_id=p_retention_id)
       AND NOT EXISTS (SELECT FROM swl_private.pf_team_document WHERE retention_id=p_retention_id) THEN
      RAISE EXCEPTION 'PF_DOCUMENT_HOLD_UNKNOWN' USING ERRCODE='22023';
    END IF;
    INSERT INTO swl_private.pf_document_hold VALUES(p_retention_id,p_case_reference)
      ON CONFLICT DO NOTHING;
  ELSE
    DELETE FROM swl_private.pf_document_hold h
      WHERE h.retention_id=p_retention_id AND h.case_reference=p_case_reference;
  END IF;
  IF FOUND THEN
    INSERT INTO swl_private.pf_document_retention_audit(retention_id,action)
      VALUES(p_retention_id,CASE WHEN p_active THEN 'hold' ELSE 'release' END);
  END IF;
END $$;

CREATE FUNCTION swl_private.pf_purge_documents()
RETURNS bigint LANGUAGE plpgsql SET search_path='' AS $$
DECLARE removed bigint;
BEGIN
  PERFORM swl_private.pf_document_retention_lock();
  WITH identity_purge AS (
    DELETE FROM swl_private.pf_identity_document d
    WHERE d.withdrawn_at <= statement_timestamp()-interval '720 hours'
      AND NOT EXISTS (SELECT FROM swl_private.pf_document_hold h WHERE h.retention_id=d.retention_id)
    RETURNING d.retention_id
  ), roster_purge AS (
    DELETE FROM swl_private.pf_team_document d USING swl_private.pf_document_consent c
    WHERE c.id=d.consent_id
      AND least(c.revoked_at,c.expires_at) <= statement_timestamp()-interval '720 hours'
      AND NOT EXISTS (SELECT FROM swl_private.pf_document_hold h WHERE h.retention_id=d.retention_id)
    RETURNING d.retention_id
  )
  INSERT INTO swl_private.pf_document_retention_audit(retention_id,action)
    SELECT retention_id,'purge' FROM identity_purge
    UNION ALL SELECT retention_id,'purge' FROM roster_purge;
  GET DIAGNOSTICS removed = ROW_COUNT;
  RETURN removed;
END $$;
REVOKE ALL ON FUNCTION swl_private.pf_document_retention_lock(), swl_private.pf_set_document_hold(uuid,uuid,boolean),
  swl_private.pf_purge_documents() FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
