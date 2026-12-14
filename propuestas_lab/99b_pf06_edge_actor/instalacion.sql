BEGIN;
SET LOCAL lock_timeout='5s';
SELECT swl_private.pf_document_retention_lock();
LOCK TABLE swl_private.pf_document_key,swl_private.pf_identity_document,swl_private.pf_team_document
  IN SHARE ROW EXCLUSIVE MODE;
DO $$ BEGIN
  IF current_user <> 'postgres'
     OR EXISTS(SELECT FROM swl_private.pf_document_key)
     OR EXISTS(SELECT FROM swl_private.pf_identity_document)
     OR EXISTS(SELECT FROM swl_private.pf_team_document)
  THEN RAISE EXCEPTION 'PF99_STORAGE_NOT_EMPTY'; END IF;
END $$;
DO $$ BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_pf_my_identity_document(text,text,text)'::regprocedure)
       IS DISTINCT FROM 'a62215c61b1a2c80867554d3be84d4cc'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_pf_team_document(uuid,uuid,text,text,text)'::regprocedure)
       IS DISTINCT FROM 'e9e1b559b35660c1751ee08b273430b9'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_can_manage_roster(uuid)'::regprocedure)
       IS DISTINCT FROM '393e41b5296a23c32b922534d51c9162'
  THEN RAISE EXCEPTION 'PF99B_CONTRACT'; END IF;
END $$;
CREATE FUNCTION swl_private.pf99b_can_manage_roster(p_team_id uuid,p_actor uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $policy$
      SELECT
          p_actor IS NOT NULL
              AND (
                    EXISTS (
                            SELECT 1
                                    FROM public.team_admins a
                                            WHERE a.team_id = p_team_id
                                                      AND a.user_id = p_actor
                                                                AND a.status = 'active'
                                                                          AND a.revoked_at IS NULL
                                                                                )
                                                                                      OR
                                                                                            EXISTS (
                                                                                                    SELECT 1
                                                                                                            FROM public.team_managers m
                                                                                                                    WHERE m.team_id = p_team_id
                                                                                                                              AND m.user_id = p_actor
                                                                                                                                        AND m.status = 'active'
                                                                                                                                                  AND m.starts_at <= now()
                                                                                                                                                            AND (
                                                                                                                                                                        m.expires_at IS NULL
                                                                                                                                                                                    OR m.expires_at > now()
                                                                                                                                                                                              )
                                                                                                                                                                                                    )
                                                                                                                                                                                                        );
                                                                                                                                                                                                        $policy$;
CREATE FUNCTION swl_private.pf99b_identity_document(p_actor uuid,p_action text,p_kind text,p_number text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE
  player uuid;

BEGIN
  SELECT i.player_id INTO player FROM swl_private.player_identity i
  WHERE i.account_id=p_actor FOR SHARE;
  IF player IS NULL THEN RAISE EXCEPTION 'PF_DOCUMENT_ACCESS' USING ERRCODE='42501'; END IF;
  CASE p_action
    WHEN 'status' THEN NULL;
    WHEN 'remove' THEN
      UPDATE swl_private.pf_identity_document d SET withdrawn_at=clock_timestamp()
      WHERE d.player_id=player AND d.withdrawn_at IS NULL;
    WHEN 'save' THEN
      PERFORM swl_private.pf_document_retention_lock();
      IF p_kind IS NULL OR p_kind NOT IN ('cedula','pasaporte','otro')
        OR coalesce(p_number,'') !~ '^v1[.][A-Za-z0-9_-]{42,252}$'
      THEN RAISE EXCEPTION 'PF_DOCUMENT_INVALID' USING ERRCODE='22023'; END IF;
      INSERT INTO swl_private.pf_identity_document(player_id,kind,encrypted_number)
      VALUES(player,p_kind,convert_to(p_number,'UTF8'))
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
$body$;
CREATE FUNCTION swl_private.pf99b_team_document(p_actor uuid,p_team uuid,p_player uuid,p_action text,p_kind text,p_number text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE
  approval uuid;
  document swl_private.pf_team_document%ROWTYPE;

BEGIN
  IF p_actor IS NULL OR swl_private.pf99b_can_manage_roster(p_team,p_actor) IS NOT TRUE
    OR NOT EXISTS (SELECT FROM public.rosters r WHERE r.team_id=p_team
      AND r.player_id=p_player AND r.removed_at IS NULL)
    OR p_action IS NULL OR p_action NOT IN ('capture','export')
  THEN RAISE EXCEPTION 'PF_DOCUMENT_ACCESS' USING ERRCODE='42501'; END IF;

  IF p_action='capture' THEN PERFORM swl_private.pf_document_retention_lock(); END IF;
  SELECT id INTO approval FROM swl_private.pf_document_consent c
  WHERE c.team_id=p_team AND c.player_id=p_player AND c.manager_id=p_actor
    AND c.scope=p_action AND c.revoked_at IS NULL AND c.expires_at>clock_timestamp()
  ORDER BY c.expires_at DESC,c.id LIMIT 1 FOR SHARE;
  IF approval IS NULL THEN RAISE EXCEPTION 'PF_DOCUMENT_CONSENT' USING ERRCODE='42501'; END IF;


  IF p_action='capture' THEN
    IF p_kind IS NULL OR p_kind NOT IN ('cedula','pasaporte','otro')
      OR coalesce(p_number,'') !~ '^v1[.][A-Za-z0-9_-]{42,252}$'
    THEN RAISE EXCEPTION 'PF_DOCUMENT_INVALID' USING ERRCODE='22023'; END IF;
    INSERT INTO swl_private.pf_team_document(team_id,player_id,consent_id,kind,encrypted_number)
    VALUES(p_team,p_player,approval,p_kind,
      convert_to(p_number,'UTF8'))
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
    convert_from(document.encrypted_number,'UTF8'));
END
$body$;
REVOKE ALL ON FUNCTION swl_private.pf99b_can_manage_roster(uuid,uuid),
  swl_private.pf99b_identity_document(uuid,text,text,text),
  swl_private.pf99b_team_document(uuid,uuid,uuid,text,text,text)
FROM PUBLIC,anon,authenticated,service_role,authenticator;
REVOKE ALL ON FUNCTION public.swl_pf_my_identity_document(text,text,text),
  public.swl_pf_team_document(uuid,uuid,text,text,text)
  FROM PUBLIC,anon,authenticated,service_role,authenticator;
DO $$ BEGIN
  IF EXISTS (SELECT FROM pg_roles r WHERE r.rolname IN ('anon','authenticated','service_role','authenticator')
    AND (has_function_privilege(r.oid,'public.swl_pf_my_identity_document(text,text,text)','EXECUTE')
      OR has_function_privilege(r.oid,'public.swl_pf_team_document(uuid,uuid,text,text,text)','EXECUTE')))
  THEN RAISE EXCEPTION 'PF99_LEGACY_ACCESS'; END IF;
END $$;
CREATE ROLE swl_pf99_edge NOLOGIN NOINHERIT;
GRANT USAGE ON SCHEMA public TO swl_pf99_edge;
CREATE FUNCTION public.swl_pf99_edge_document(p_actor uuid,p_action text,
  p_team uuid DEFAULT NULL,p_player uuid DEFAULT NULL,p_kind text DEFAULT NULL,
  p_envelope text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
  IF p_actor IS NULL OR p_action IS NULL
    OR (p_team IS NULL) <> (p_player IS NULL)
    OR ((p_action IN ('save','capture')) IS DISTINCT FROM (p_envelope IS NOT NULL))
  THEN RAISE EXCEPTION 'PF_DOCUMENT_INVALID' USING ERRCODE='22023'; END IF;
  IF p_team IS NULL THEN
    RETURN swl_private.pf99b_identity_document(p_actor,p_action,p_kind,p_envelope);
  END IF;
  RETURN swl_private.pf99b_team_document(p_actor,p_team,p_player,p_action,p_kind,p_envelope);
END $$;
REVOKE ALL ON FUNCTION public.swl_pf99_edge_document(uuid,text,uuid,uuid,text,text)
  FROM PUBLIC,anon,authenticated,service_role,authenticator;
GRANT EXECUTE ON FUNCTION public.swl_pf99_edge_document(uuid,text,uuid,uuid,text,text) TO swl_pf99_edge;
COMMIT;
