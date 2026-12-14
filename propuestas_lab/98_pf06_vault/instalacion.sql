BEGIN;
SET LOCAL lock_timeout='5s';
SELECT swl_private.pf_document_retention_lock();
LOCK TABLE swl_private.pf_document_key, swl_private.pf_identity_document,
  swl_private.pf_team_document IN SHARE ROW EXCLUSIVE MODE;

DO $$
BEGIN
  IF current_user <> 'postgres'
     OR EXISTS (SELECT FROM swl_private.pf_document_key)
     OR EXISTS (SELECT FROM swl_private.pf_identity_document)
     OR EXISTS (SELECT FROM swl_private.pf_team_document)
     OR EXISTS (SELECT FROM vault.secrets WHERE name='swl_pf98_document_key')
     OR current_setting('pgaudit.log_parameter',true) IS DISTINCT FROM 'off'
     OR coalesce(current_setting('auto_explain.log_min_duration',true),'-1') <> '-1'
  THEN RAISE EXCEPTION 'PF98_PREFLIGHT'; END IF;
  IF NOT EXISTS (
    SELECT FROM cron.job j WHERE j.jobname='swl-push-dispatch-minute' AND j.active
      AND j.username='postgres' AND j.command ~* '^\s*select\s+public\.swl_push_dispatch_tick\(\)\s*;?\s*$'
  ) THEN RAISE EXCEPTION 'PF98_DISPATCH_CONTRACT'; END IF;
  IF NOT has_table_privilege(current_user,'vault.decrypted_secrets','SELECT')
     OR NOT has_table_privilege(current_user,'vault.secrets','DELETE')
  THEN RAISE EXCEPTION 'PF98_OWNER_PRIVILEGES'; END IF;
END $$;

CREATE TABLE swl_private.pf98_vault_acl (had_select boolean NOT NULL);
ALTER TABLE swl_private.pf98_vault_acl ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf98_vault_acl FROM PUBLIC,anon,authenticated,service_role;
DO $$
BEGIN
  IF EXISTS (SELECT FROM pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) a
    WHERE c.oid='vault.decrypted_secrets'::regclass
      AND a.grantee='service_role'::regrole AND a.privilege_type='SELECT'
      AND (a.is_grantable OR a.grantor<>current_user::regrole))
  THEN RAISE EXCEPTION 'PF98_VAULT_ACL_GRANTOR'; END IF;
END $$;
INSERT INTO swl_private.pf98_vault_acl
SELECT has_table_privilege('service_role','vault.decrypted_secrets','SELECT');
REVOKE SELECT ON vault.decrypted_secrets FROM service_role;
DO $$
BEGIN
  IF EXISTS (SELECT FROM pg_roles r WHERE r.rolname IN ('anon','authenticated','service_role','authenticator')
    AND (r.rolsuper OR pg_has_role(r.oid,'postgres','USAGE') OR pg_has_role(r.oid,'postgres','SET')
      OR has_any_column_privilege(r.oid,'vault.decrypted_secrets','SELECT')
      OR has_table_privilege(r.oid,'vault.secrets','INSERT,UPDATE,DELETE,TRUNCATE')
      OR EXISTS (SELECT FROM pg_proc p WHERE p.pronamespace='vault'::regnamespace
        AND (p.proname LIKE '%decrypt%' OR p.proname='update_secret')
        AND has_function_privilege(r.oid,p.oid,'EXECUTE'))))
  THEN RAISE EXCEPTION 'PF98_VAULT_ISOLATION'; END IF;
END $$;

CREATE FUNCTION swl_private.pf98_document_key() RETURNS text
LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE material text;
BEGIN
  IF current_setting('pgaudit.log_parameter',true) IS DISTINCT FROM 'off'
     OR coalesce(current_setting('auto_explain.log_min_duration',true),'-1') <> '-1'
  THEN RAISE EXCEPTION 'PF_DOCUMENT_STORAGE_UNAVAILABLE'; END IF;
  SELECT decrypted_secret INTO STRICT material FROM vault.decrypted_secrets
    WHERE name='swl_pf98_document_key';
  IF material IS NULL OR material !~ '^[a-f0-9]{64}$'
  THEN RAISE EXCEPTION 'PF_DOCUMENT_STORAGE_UNAVAILABLE'; END IF;
  RETURN material;
EXCEPTION WHEN OTHERS THEN
  RAISE EXCEPTION 'PF_DOCUMENT_STORAGE_UNAVAILABLE';
END $$;
REVOKE ALL ON FUNCTION swl_private.pf98_document_key() FROM PUBLIC,anon,authenticated,service_role,authenticator;

-- No literal or bind value carries the key. Only a UUID comes back from Vault.
DO $$
BEGIN
  PERFORM vault.create_secret(encode(extensions.gen_random_bytes(32),'hex'),
                             'swl_pf98_document_key','SWL V5.9 PF-06');
  IF NOT EXISTS (SELECT FROM vault.secrets WHERE name='swl_pf98_document_key')
  THEN RAISE EXCEPTION 'PF98_VAULT_PROVISION'; END IF;
EXCEPTION WHEN OTHERS THEN
  RAISE EXCEPTION 'PF98_VAULT_PROVISION';
END $$;

DO $patch$
DECLARE fn regprocedure; previous text; replacement text; ddl text; meta jsonb;
BEGIN
  FOR fn,previous,replacement IN VALUES
    ('public.swl_pf_my_identity_document(text,text,text)'::regprocedure,$before$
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
$before$,$after$
DECLARE
  player uuid;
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
      INSERT INTO swl_private.pf_identity_document(player_id,kind,encrypted_number)
      VALUES(player,p_kind,extensions.pgp_sym_encrypt(document_number,swl_private.pf98_document_key(),'cipher-algo=aes256'))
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
$after$),
('public.swl_pf_team_document(uuid,uuid,text,text,text)'::regprocedure,$before$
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
$before$,$after$
DECLARE
  actor uuid := auth.uid();
  approval uuid;
  document swl_private.pf_team_document%ROWTYPE;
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


  IF p_action='capture' THEN
    IF p_kind IS NULL OR p_kind NOT IN ('cedula','pasaporte','otro')
      OR document_number !~ '^[[:alnum:]][[:alnum:] -]{2,39}$'
    THEN RAISE EXCEPTION 'PF_DOCUMENT_INVALID' USING ERRCODE='22023'; END IF;
    INSERT INTO swl_private.pf_team_document(team_id,player_id,consent_id,kind,encrypted_number)
    VALUES(p_team,p_player,approval,p_kind,
      extensions.pgp_sym_encrypt(document_number,swl_private.pf98_document_key(),'cipher-algo=aes256'))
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
    extensions.pgp_sym_decrypt(document.encrypted_number,swl_private.pf98_document_key()));
END
$after$)
  LOOP
    IF (SELECT prosrc FROM pg_proc WHERE oid=fn) IS DISTINCT FROM previous
      OR (SELECT proowner FROM pg_proc WHERE oid=fn) <> current_user::regrole
    THEN RAISE EXCEPTION 'PF98_DOCUMENT_CONTRACT %',fn; END IF;
    ddl:=pg_get_functiondef(fn);
    SELECT to_jsonb(p)-'prosrc' INTO STRICT meta FROM pg_proc p WHERE oid=fn;
    EXECUTE replace(ddl,previous,replacement);
    IF meta IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid=fn)
    THEN RAISE EXCEPTION 'PF98_DOCUMENT_ACL'; END IF;
  END LOOP;
END $patch$;
COMMIT;
