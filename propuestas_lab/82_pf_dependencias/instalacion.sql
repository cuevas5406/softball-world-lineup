-- SWL V5.9 LAB. Ante un error, detener el cliente y ejecutar ROLLBACK.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='90s';
SET LOCAL row_security=off;

CREATE FUNCTION pg_temp.pf_snapshot(p_include_new boolean) RETURNS jsonb
LANGUAGE plpgsql SET search_path='' AS $snapshot$
DECLARE rel text; digest text; result jsonb := '{}'::jsonb;
BEGIN
  FOR rel IN
    SELECT format('%I.%I',n.nspname,c.relname)
      FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
      WHERE c.relkind IN ('r','p') AND
        (n.nspname IN ('public','swl_private') OR
          (n.nspname='auth' AND c.relname IN ('users','identities','sessions','mfa_factors')))
        AND (p_include_new OR c.relname NOT IN
          ('pf_player_registration','pf_link_request','pf_publication_audit'))
      ORDER BY 1
  LOOP
    EXECUTE format(
      'SELECT md5(count(*)::text || '':'' || coalesce(string_agg(h, '''' ORDER BY h), '''')) '
      'FROM (SELECT md5(to_jsonb(t)::text) h FROM %s t) hashed', rel::regclass
    ) INTO digest;
    result := result || jsonb_build_object(rel,digest);
  END LOOP;
  RETURN result || jsonb_build_object('sequences',(
      SELECT coalesce(jsonb_agg(to_jsonb(s) ORDER BY schemaname,sequencename),'[]')
      FROM pg_catalog.pg_sequences s WHERE schemaname IN ('public','swl_private')
    ));
END
$snapshot$;


CREATE FUNCTION pg_temp.pf_catalog() RETURNS jsonb
LANGUAGE sql SET search_path='' AS $catalog$
  SELECT jsonb_build_array(
    (SELECT md5(coalesce(string_agg(md5(to_jsonb(p)::text),'' ORDER BY p.oid),''))
       FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
       WHERE n.nspname IN ('public','swl_private') AND p.prokind IN ('f','p')
         AND p.oid NOT IN (SELECT to_regprocedure(s) FROM unnest(ARRAY['public.swl_v56_set_position_values(uuid,text,text)',
  'public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)',
  'public.swl_v59_fan_players(text,uuid,uuid,integer,integer)',
  'public.swl_v59_fan_team_search(text)',
  'swl_private.v59_notice_start_guard()',
  'swl_private.v59_notice_game()',
  'public.swl_v59_notice_tick()',
  'public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)',
  'public.swl_pf_link_request(text,text,uuid,uuid,uuid)',
  'public.swl_pf_publication(text,uuid,uuid,boolean,boolean,text)',
  'public.swl_pf_register_public_player(uuid,uuid,text,text,text,text,text,text,boolean,boolean,text)']::text[]) s
                            WHERE to_regprocedure(s) IS NOT NULL)),
    (SELECT md5(coalesce(string_agg(md5(to_jsonb(t)::text),'' ORDER BY t.oid),''))
       FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid
       JOIN pg_namespace n ON n.oid=c.relnamespace
       WHERE n.nspname IN ('public','swl_private') AND NOT t.tgisinternal)
  )
$catalog$;


DO $pre$
DECLARE signature text; player_check record; accepts_dh boolean;
BEGIN
  IF current_setting('server_version_num')::integer <> 170011 THEN
    RAISE EXCEPTION 'PF_CONSOLIDADA_VERSION: se requiere PostgreSQL 17.11';
  END IF;
  FOREACH signature IN ARRAY ARRAY['public.swl_v56_set_position_values(uuid,text,text)',
  'public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)',
  'public.swl_v59_fan_players(text,uuid,uuid,integer,integer)',
  'public.swl_v59_fan_team_search(text)',
  'swl_private.v59_notice_start_guard()',
  'swl_private.v59_notice_game()',
  'public.swl_v59_notice_tick()',
  'public.swl_sign_player(uuid,uuid,boolean)',
  'public.swl_can_manage_roster(uuid)',
  'swl_private.v59_fan_can_list(uuid)',
  'swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid)',
  'swl_private.v59_notice_emit(text,text,text,text,uuid,uuid,uuid,uuid,boolean,uuid)']::text[]
  LOOP
    IF to_regprocedure(signature) IS NULL THEN
      RAISE EXCEPTION 'PF_CONSOLIDADA_DEPENDENCIA: %',signature;
    END IF;
  END LOOP;
  IF to_regclass('swl_private.player_invitation') IS NULL
     OR to_regclass('swl_private.v59_whatsapp_invitation') IS NULL
     OR to_regclass('swl_private.player_link_audit') IS NULL
     OR (SELECT count(DISTINCT tgfoid) FROM pg_trigger
         WHERE tgrelid='public.swl_live_games'::regclass AND tgenabled IN ('O','A')
           AND tgfoid IN ('swl_private.v59_notice_start_guard()'::regprocedure,
                          'swl_private.v59_notice_game()'::regprocedure)) <> 2
  THEN RAISE EXCEPTION 'PF_CONSOLIDADA_CONTRATO'; END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v56_set_position_values(uuid,text,text)'::regprocedure) IS DISTINCT FROM 'aa93bde3907550afca291e3f6cf3aad6' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)'::regprocedure) IS DISTINCT FROM '1664d0b2424853fb25c802e4f014eb30' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure) IS DISTINCT FROM '229be05a16a987486e36a2044be602b4' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_team_search(text)'::regprocedure) IS DISTINCT FROM '38029afcc98089cb3160f205392542a5' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_notice_start_guard()'::regprocedure) IS DISTINCT FROM '5162aada076c51c75ada23286460cf8d' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_notice_game()'::regprocedure) IS DISTINCT FROM 'cc5a2ef1a80faf60ed62affc928adcf6' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_notice_tick()'::regprocedure) IS DISTINCT FROM '4f75aa7175d2579ee963f0d0431ef01f'
  THEN RAISE EXCEPTION 'PF82_DEFINICION_PREVIA_DIFERENTE'; END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid)'))
       IS DISTINCT FROM '3b70bcc9481930facaca7e1740c0db3a'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('swl_private.v58_owner(uuid)'))
       IS DISTINCT FROM '4285245235f49eeaaeaeac5384eb70d6'
     OR EXISTS (SELECT FROM unnest(ARRAY['anon','authenticated','service_role']) r
       WHERE has_function_privilege(r,'swl_private.v58_check_link_issuer(uuid,uuid,uuid,uuid)','EXECUTE'))
     OR NOT EXISTS (SELECT FROM pg_trigger WHERE tgname='v59_notice_request_wake' AND tgenabled='O'
       AND tgrelid='swl_private.v59_notice_inbox'::regclass)
     OR to_regclass('swl_private.pf_document_key') IS NULL
     OR to_regclass('swl_private.pf_challenge_archive') IS NULL
     OR to_regclass('swl_private.v59_fielding_event') IS NULL
     OR to_regclass('swl_private.pf_stadium') IS NULL
     OR to_regclass('swl_private.pf_external_invite') IS NULL
  THEN RAISE EXCEPTION 'PF82_CONTRATO_LAB'; END IF;
  FOREACH signature IN ARRAY ARRAY['public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)',
  'public.swl_pf_link_request(text,text,uuid,uuid,uuid)',
  'public.swl_pf_publication(text,uuid,uuid,boolean,boolean,text)',
  'public.swl_pf_register_public_player(uuid,uuid,text,text,text,text,text,text,boolean,boolean,text)']::text[] LOOP
    IF to_regprocedure(signature) IS NOT NULL THEN
      RAISE EXCEPTION 'PF_CONSOLIDADA_ESTADO_PREVIO: %',signature;
    END IF;
  END LOOP;
  IF NOT false THEN
    FOR player_check IN
      SELECT conname, pg_get_expr(conbin,conrelid) AS expression FROM pg_constraint
      WHERE conrelid='public.players'::regclass AND contype='c'
        AND conkey && ARRAY(SELECT attnum FROM pg_attribute
          WHERE attrelid='public.players'::regclass
            AND attname IN ('primary_position','secondary_position'))
    LOOP
      EXECUTE format(
        'SELECT (%s) IS NOT FALSE FROM (SELECT (jsonb_populate_record(NULL::public.players,'
        'coalesce((SELECT to_jsonb(p) FROM public.players p LIMIT 1),jsonb_build_object())'
        '||jsonb_build_object(''primary_position'',''DH'',''secondary_position'',''1B''))).*) players',
        player_check.expression
      ) INTO accepts_dh;
      IF accepts_dh IS NOT TRUE THEN
        RAISE EXCEPTION 'PF82_DH_NO_ADMITIDO: %',player_check.conname;
      END IF;
    END LOOP;
  END IF;

  IF to_regclass('swl_private.pf_player_registration') IS NOT NULL
     OR to_regclass('swl_private.pf_link_request') IS NOT NULL
     OR to_regclass('swl_private.pf_publication_audit') IS NOT NULL
  THEN RAISE EXCEPTION 'PF82_TABLAS_PREEXISTENTES'; END IF;

  IF (SELECT count(*) FROM public.swl_live_games
    WHERE regexp_replace(upper(game_pin::text),'^SWL-','') IN ('192233','044847','723115')) <> 3
  THEN RAISE EXCEPTION 'PF_CONSOLIDADA_PARTIDOS_PROTEGIDOS'; END IF;

  IF has_function_privilege('anon','public.swl_v59_notice_tick()','EXECUTE')
    OR has_function_privilege('authenticated','public.swl_v59_notice_tick()','EXECUTE')
    OR NOT has_function_privilege('service_role','public.swl_v59_notice_tick()','EXECUTE')
  THEN RAISE EXCEPTION 'PF_CONSOLIDADA_ACL_TICK'; END IF;

END
$pre$;
CREATE TEMP TABLE pf_consolidada_baseline ON COMMIT DROP AS
SELECT pg_temp.pf_snapshot(false) AS digest, pg_temp.pf_catalog() AS catalog,
  (SELECT jsonb_object_agg(p.oid,to_jsonb(ROW(p.proowner,p.proacl)))
    FROM pg_proc p WHERE p.oid=ANY(ARRAY['public.swl_v56_set_position_values(uuid,text,text)',
  'public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)',
  'public.swl_v59_fan_players(text,uuid,uuid,integer,integer)',
  'public.swl_v59_fan_team_search(text)',
  'swl_private.v59_notice_start_guard()',
  'swl_private.v59_notice_game()',
  'public.swl_v59_notice_tick()']::regprocedure[])) AS acl;

-- 60_pf_registro/instalacion.sql
create or replace function public.swl_v56_set_position_values(
  p_player_id uuid, p_primary_position text, p_secondary_position text
) returns void
language plpgsql security invoker set search_path = ''
as $$
declare
  primary_pos text := upper(btrim(coalesce(p_primary_position,'')));
  secondary_pos text := nullif(upper(btrim(p_secondary_position)), '');
begin
  if primary_pos not in ('P','C','1B','2B','3B','SS','LF','CF','RF','SF','EP','DH') then
    raise exception 'La posición principal debe ser válida.';
  end if;
  if secondary_pos is not null and (primary_pos = secondary_pos
      or secondary_pos not in ('P','C','1B','2B','3B','SS','LF','CF','RF','SF')) then
    raise exception 'La posición secundaria debe ser válida y distinta de la principal.';
  end if;
  update public.players set primary_position = primary_pos, secondary_position = secondary_pos
    where id = p_player_id;
  if not found then raise exception 'Pelotero no encontrado.'; end if;
end;
$$;

create or replace function public.swl_v56_register_player_positions(
  p_team_id uuid, p_first_name text, p_last_name text, p_jersey_number text,
  p_primary_position text, p_secondary_position text, p_photo_url text
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  registration jsonb;
  player_id uuid;
begin
  if auth.uid() is null or public.swl_can_manage_roster(p_team_id) is not true then
    raise exception using errcode = '42501', message = 'Registro reservado al mánager autorizado.';
  end if;
  -- Reutiliza el registro actual y su generador SWL; firma verificada en LAB.
  select to_jsonb(r) into strict registration
    from public.swl_register_player(
      p_first_name => p_first_name, p_last_name => p_last_name,
      p_jersey_number => p_jersey_number, p_primary_position => case when upper(btrim(p_primary_position)) = 'DH'
        then 'EP' else p_primary_position end,
      p_photo_url => p_photo_url
    ) as r;
  if coalesce(registration->>'v_player_id', registration->>'player_id', registration->>'id') is null then
    raise exception 'El registro no devolvió el identificador del pelotero; verificar contrato de LAB.';
  end if;
  player_id := coalesce(registration->>'v_player_id', registration->>'player_id', registration->>'id')::uuid;
  perform public.swl_v56_set_position_values(player_id, p_primary_position, p_secondary_position);
  return registration;
end;
$$;

CREATE TABLE IF NOT EXISTS swl_private.pf_player_registration (
  actor uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  team_id uuid NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
  request_id uuid NOT NULL,
  payload_hash bytea NOT NULL,
  player_id uuid NOT NULL REFERENCES public.players(id) ON DELETE CASCADE,
  PRIMARY KEY(actor, team_id, request_id)
);
ALTER TABLE swl_private.pf_player_registration ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_player_registration FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_register_and_sign(
  p_team_id uuid, p_request_id uuid, p_first_name text, p_last_name text,
  p_jersey_number text, p_primary_position text, p_secondary_position text, p_photo_url text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $registration$
DECLARE
  actor_id uuid := auth.uid();
  first_name text := btrim(coalesce(p_first_name,''));
  last_name text := btrim(coalesce(p_last_name,''));
  jersey text := btrim(coalesce(p_jersey_number,''));
  primary_pos text := coalesce(nullif(upper(btrim(p_primary_position)),''),'EP');
  secondary_pos text := upper(btrim(coalesce(p_secondary_position,'')));
  photo text := btrim(coalesce(p_photo_url,''));
  fingerprint bytea;
  receipt swl_private.pf_player_registration%ROWTYPE;
  result jsonb;
  registered uuid;
BEGIN
  IF actor_id IS NULL OR NOT coalesce(public.swl_can_manage_roster(p_team_id),false) THEN
    RAISE EXCEPTION 'Registro reservado al mánager autorizado.' USING ERRCODE='42501';
  END IF;
  IF p_request_id IS NULL OR length(first_name) NOT BETWEEN 1 AND 100
    OR length(last_name) NOT BETWEEN 1 AND 100 THEN
    RAISE EXCEPTION 'Nombre y apellido obligatorios.' USING ERRCODE='22023';
  END IF;
  fingerprint := sha256(convert_to(jsonb_build_array(first_name,last_name,jersey,primary_pos,secondary_pos,photo)::text,'UTF8'));
  PERFORM pg_advisory_xact_lock(hashtextextended(actor_id::text||':'||p_team_id::text||':'||p_request_id::text,0));
  SELECT * INTO receipt FROM swl_private.pf_player_registration r
    WHERE r.actor=actor_id AND r.team_id=p_team_id AND r.request_id=p_request_id;
  IF FOUND THEN
    IF receipt.payload_hash IS DISTINCT FROM fingerprint THEN
      RAISE EXCEPTION 'PF_REGISTRATION_REPLAY_MISMATCH' USING ERRCODE='22023';
    END IF;
    SELECT jsonb_build_object('player_id',p.id,'universal_id',p.universal_id)
      INTO STRICT result FROM public.players p WHERE p.id=receipt.player_id;
    RETURN result;
  END IF;
  IF primary_pos NOT IN ('P','C','1B','2B','3B','SS','LF','CF','RF','SF','EP','DH') THEN
    RAISE EXCEPTION 'La posición principal debe ser válida.' USING ERRCODE='22023';
  END IF;
  IF secondary_pos<>'' AND (secondary_pos=primary_pos OR
    secondary_pos NOT IN ('P','C','1B','2B','3B','SS','LF','CF','RF','SF')) THEN
    RAISE EXCEPTION 'La posición secundaria debe ser válida y distinta de la principal.' USING ERRCODE='22023';
  END IF;
  result := public.swl_v56_register_player_positions(
    p_team_id,first_name,last_name,jersey,primary_pos,secondary_pos,photo);
  registered := coalesce(result->>'v_player_id',result->>'player_id',result->>'id')::uuid;
  IF registered IS NULL THEN RAISE EXCEPTION 'PF_REGISTRATION_UNCONFIRMED'; END IF;
  PERFORM public.swl_sign_player(p_team_id,registered,false);
  IF NOT EXISTS (SELECT FROM public.rosters r WHERE r.team_id=p_team_id AND r.player_id=registered
      AND r.removed_at IS NULL AND r.is_refuerzo IS FALSE) THEN
    RAISE EXCEPTION 'PF_REGISTRATION_ROSTER_UNCONFIRMED';
  END IF;
  INSERT INTO swl_private.pf_player_registration VALUES
    (actor_id,p_team_id,p_request_id,fingerprint,registered);
  RETURN (SELECT jsonb_build_object('player_id',p.id,'universal_id',p.universal_id)
          FROM public.players p WHERE p.id=registered);
END
$registration$;

REVOKE ALL ON FUNCTION public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)
  TO authenticated;

DO $check$
BEGIN
  IF has_function_privilege('anon','public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)','EXECUTE')
    OR to_regprocedure('public.swl_sign_player(uuid,uuid,boolean)') IS NULL
    OR NOT has_function_privilege('authenticated','public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)','EXECUTE')
    OR has_function_privilege('anon','public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)','EXECUTE')
    OR has_function_privilege('authenticated','public.swl_v56_set_position_values(uuid,text,text)','EXECUTE') THEN
    RAISE EXCEPTION 'PF_01_PERMISOS';
  END IF;
END
$check$;
-- 64_pf_invitacion/instalacion.sql

CREATE TABLE IF NOT EXISTS swl_private.pf_link_request (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  claimant uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  player_id uuid NOT NULL REFERENCES public.players(id) ON DELETE CASCADE,
  team_id uuid NOT NULL REFERENCES public.teams(id) ON DELETE CASCADE,
  email_hash bytea NOT NULL,
  expires_at timestamptz NOT NULL,
  UNIQUE (claimant)
);
ALTER TABLE swl_private.pf_link_request ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_link_request FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_link_request(
  p_action text, p_code text DEFAULT NULL, p_team uuid DEFAULT NULL,
  p_player uuid DEFAULT NULL, p_request uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $link$
DECLARE
  actor uuid := auth.uid();
  target_player uuid;
  target_team uuid;
  verified_email text;
  request swl_private.pf_link_request%ROWTYPE;
BEGIN
  IF actor IS NULL THEN RAISE EXCEPTION 'PF_LINK_ACCESS' USING ERRCODE='42501'; END IF;
  -- Same lock used by the legacy claim and invitation paths.
  PERFORM pg_advisory_xact_lock(584801);
  IF p_action='request' THEN
    SELECT u.email INTO verified_email FROM auth.users u WHERE u.id=actor
      AND u.email_confirmed_at IS NOT NULL AND nullif(u.email,'') IS NOT NULL FOR SHARE;
    IF verified_email IS NULL OR coalesce(p_code,'') !~ '^SWL-[A-Z0-9]{2,24}$' THEN
      RAISE EXCEPTION 'PF_LINK_REQUEST_INVALID' USING ERRCODE='22023';
    END IF;
    IF EXISTS(SELECT FROM swl_private.player_identity i WHERE i.account_id=actor) THEN
      RETURN jsonb_build_object('state','linked');
    END IF;
    SELECT p.id,r.team_id INTO target_player,target_team FROM public.players p
      JOIN public.rosters r ON r.player_id=p.id AND r.removed_at IS NULL AND r.is_refuerzo IS FALSE
      WHERE p.universal_id=p_code AND NOT EXISTS(
        SELECT FROM swl_private.player_identity i WHERE i.player_id=p.id)
        AND 1=(SELECT count(*) FROM public.rosters rr WHERE rr.player_id=p.id
          AND rr.removed_at IS NULL AND rr.is_refuerzo IS FALSE);
    -- A public code cannot distinguish a nonexistent, reserved or already linked profile.
    IF target_player IS NOT NULL THEN
      INSERT INTO swl_private.pf_link_request(claimant,player_id,team_id,email_hash,expires_at)
      VALUES(actor,target_player,target_team,sha256(convert_to(verified_email,'UTF8')),now()+interval '24 hours')
      ON CONFLICT (claimant) DO UPDATE SET id=gen_random_uuid(),player_id=EXCLUDED.player_id,
        team_id=EXCLUDED.team_id,email_hash=EXCLUDED.email_hash,expires_at=EXCLUDED.expires_at
      WHERE pf_link_request.expires_at<=now();
    END IF;
    RETURN jsonb_build_object('state','requested');
  END IF;
  PERFORM swl_private.v58_check_link_issuer(actor,p_team,p_player);
  IF p_action='status' THEN
    IF EXISTS(SELECT FROM swl_private.player_identity i WHERE i.player_id=p_player) THEN
      RETURN jsonb_build_object('state','linked');
    END IF;
    RETURN jsonb_build_object('state','review','requests',coalesce((
      SELECT jsonb_agg(jsonb_build_object('id',r.id,'email',u.email) ORDER BY expires_at)
      FROM swl_private.pf_link_request r JOIN auth.users u ON u.id=r.claimant
      WHERE r.player_id=p_player AND r.team_id=p_team AND r.expires_at>now()
        AND u.email_confirmed_at IS NOT NULL AND sha256(convert_to(u.email,'UTF8'))=r.email_hash
    ),'[]'::jsonb));
  END IF;
  IF p_action IS NULL OR p_action NOT IN ('approve','reject') THEN
    RAISE EXCEPTION 'PF_LINK_ACTION' USING ERRCODE='22023';
  END IF;
  SELECT * INTO request FROM swl_private.pf_link_request r WHERE r.id=p_request
    AND r.player_id=p_player AND r.team_id=p_team AND r.expires_at>now() FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'PF_LINK_EXPIRED' USING ERRCODE='22023'; END IF;
  IF p_action='reject' THEN
    UPDATE swl_private.pf_link_request SET expires_at=now() WHERE id=request.id;
    RETURN jsonb_build_object('state','rejected');
  END IF;
  PERFORM swl_private.v58_check_link_issuer(actor,p_team,p_player,request.claimant);
  PERFORM 1 FROM auth.users u WHERE u.id=request.claimant AND u.email_confirmed_at IS NOT NULL
    AND sha256(convert_to(u.email,'UTF8'))=request.email_hash FOR SHARE;
  IF NOT FOUND OR EXISTS(SELECT FROM swl_private.player_identity i
    WHERE i.account_id=request.claimant OR i.player_id=p_player)
    OR EXISTS(SELECT FROM swl_private.player_invitation i WHERE i.expires_at>now()
      AND (i.account_id=request.claimant OR i.player_id=p_player))
    OR EXISTS(SELECT FROM swl_private.v59_whatsapp_invitation i WHERE i.expires_at>now()
      AND (i.claimant=request.claimant OR i.player_id=p_player)) THEN
    RAISE EXCEPTION 'PF_LINK_CONFLICT' USING ERRCODE='42501';
  END IF;
  INSERT INTO swl_private.player_identity(account_id,player_id) VALUES(request.claimant,p_player);
  INSERT INTO swl_private.player_link_audit(action,actor,account_id,player_id,team_id)
    VALUES('claimed',actor,request.claimant,p_player,p_team);
  DELETE FROM swl_private.pf_link_request r WHERE r.player_id=p_player OR r.claimant=request.claimant;
  RETURN jsonb_build_object('state','linked');
END
$link$;
REVOKE ALL ON FUNCTION public.swl_pf_link_request(text,text,uuid,uuid,uuid)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_link_request(text,text,uuid,uuid,uuid) TO authenticated;
-- 63_pf_visibilidad/instalacion.sql

CREATE TABLE IF NOT EXISTS swl_private.pf_publication_audit (
  player_id uuid NOT NULL REFERENCES public.players(id) ON DELETE RESTRICT,
  actor_id uuid NOT NULL,
  team_id uuid,
  action text NOT NULL CHECK(action IN ('authorize','withdraw')),
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE swl_private.pf_publication_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_publication_audit FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_publication(
  p_action text, p_player uuid, p_team uuid DEFAULT NULL,
  p_adult_verified boolean DEFAULT false, p_consent_verified boolean DEFAULT false,
  p_reference text DEFAULT NULL
) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $publication$
DECLARE
  actor uuid := auth.uid();
  own_profile boolean;
  recorded_authorization swl_private.v59_fan_adult_authorization%ROWTYPE;
BEGIN
  IF actor IS NULL OR p_player IS NULL THEN
    RAISE EXCEPTION 'PF_PUBLICATION_ACCESS' USING ERRCODE='42501';
  END IF;
  PERFORM 1 FROM public.players p WHERE p.id=p_player FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'PF_PUBLICATION_ACCESS' USING ERRCODE='42501'; END IF;
  SELECT EXISTS(SELECT FROM swl_private.player_identity i
    WHERE i.player_id=p_player AND i.account_id=actor) INTO own_profile;
  IF NOT own_profile THEN
    IF NOT coalesce(public.swl_can_manage_roster(p_team),false) THEN
      RAISE EXCEPTION 'PF_PUBLICATION_ACCESS' USING ERRCODE='42501';
    END IF;
    PERFORM 1 FROM public.rosters r WHERE r.player_id=p_player AND r.team_id=p_team
      AND r.removed_at IS NULL AND r.is_refuerzo IS FALSE FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'PF_PUBLICATION_ACCESS' USING ERRCODE='42501'; END IF;
  END IF;
  SELECT * INTO recorded_authorization FROM swl_private.v59_fan_adult_authorization a
    WHERE a.player_id=p_player FOR UPDATE;
  IF p_action='status' THEN
    RETURN CASE WHEN recorded_authorization.revoked_at IS NOT NULL THEN 'withdrawn'
      WHEN swl_private.v59_fan_can_list(p_player) THEN 'public'
      WHEN recorded_authorization.player_id IS NOT NULL THEN 'hidden' ELSE 'pending' END;
  ELSIF p_action='authorize' THEN
    IF recorded_authorization.revoked_at IS NOT NULL OR EXISTS(
      SELECT FROM swl_private.v59_public_player v WHERE v.player_id=p_player AND NOT v.listed
    ) THEN
      RAISE EXCEPTION 'PF_PUBLICATION_WITHDRAWN' USING ERRCODE='42501';
    END IF;
    IF recorded_authorization.player_id IS NOT NULL THEN RETURN 'public'; END IF;
    IF p_adult_verified IS NOT TRUE OR p_consent_verified IS NOT TRUE OR
       coalesce(p_reference,'') !~ '^AUT-[A-Z2-9]{8,24}$' THEN
      RAISE EXCEPTION 'PF_PUBLICATION_EVIDENCE' USING ERRCODE='22023';
    END IF;
    INSERT INTO swl_private.v59_fan_adult_authorization(player_id,evidence_ref)
      VALUES(p_player,p_reference);
  ELSIF p_action='withdraw' THEN
    IF recorded_authorization.player_id IS NULL THEN RETURN 'pending'; END IF;
    IF recorded_authorization.revoked_at IS NOT NULL THEN RETURN 'withdrawn'; END IF;
    UPDATE swl_private.v59_fan_adult_authorization
      SET revoked_at=now() WHERE player_id=p_player;
  ELSE
    RAISE EXCEPTION 'PF_PUBLICATION_ACTION' USING ERRCODE='22023';
  END IF;
  INSERT INTO swl_private.pf_publication_audit(player_id,actor_id,team_id,action)
    VALUES(p_player,actor,CASE WHEN own_profile THEN NULL ELSE p_team END,p_action);
  RETURN CASE WHEN p_action='withdraw' THEN 'withdrawn' ELSE 'public' END;
END
$publication$;
REVOKE ALL ON FUNCTION public.swl_pf_publication(text,uuid,uuid,boolean,boolean,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_publication(text,uuid,uuid,boolean,boolean,text)
  TO authenticated;
-- 65_pf_visibilidad_alta/instalacion.sql
CREATE FUNCTION public.swl_pf_register_public_player(
  p_team_id uuid, p_request_id uuid, p_first_name text, p_last_name text,
  p_jersey_number text, p_primary_position text, p_secondary_position text,
  p_photo_url text, p_adult_verified boolean, p_consent_verified boolean,
  p_reference text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $registration$
DECLARE
  registered jsonb;
  player uuid;
  publication text;
BEGIN
  IF p_adult_verified IS NOT TRUE OR p_consent_verified IS NOT TRUE
      OR coalesce(p_reference,'') !~ '^AUT-[A-Z2-9]{8,24}$' THEN
    RAISE EXCEPTION 'PF_PUBLICATION_EVIDENCE' USING ERRCODE='22023';
  END IF;
  registered := public.swl_pf_register_and_sign(
    p_team_id,p_request_id,p_first_name,p_last_name,p_jersey_number,
    p_primary_position,p_secondary_position,p_photo_url);
  player := (registered->>'player_id')::uuid;
  publication := public.swl_pf_publication('status',player,p_team_id);
  IF publication='pending' THEN
    publication := public.swl_pf_publication('authorize',player,p_team_id,
      p_adult_verified,p_consent_verified,p_reference);
  END IF;
  RETURN registered || jsonb_build_object('publication',publication);
END
$registration$;
REVOKE ALL ON FUNCTION public.swl_pf_register_public_player(
  uuid,uuid,text,text,text,text,text,text,boolean,boolean,text)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_register_public_player(
  uuid,uuid,text,text,text,text,text,text,boolean,boolean,text)
  TO authenticated;
-- 61_pf_busqueda/instalacion.sql
CREATE OR REPLACE FUNCTION public.swl_v59_fan_players(
  p_term text DEFAULT NULL, p_player_id uuid DEFAULT NULL, p_team_id uuid DEFAULT NULL,
  p_limit integer DEFAULT 25, p_offset integer DEFAULT 0
)
RETURNS TABLE (id uuid, name text, code text, number text, primary_position text,
  secondary_position text, photo_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $directory$
  WITH query AS (SELECT lower(translate(btrim(coalesce(p_term,'')),'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')) term)
  SELECT p.id,concat_ws(' ',p.first_name,p.last_name),p.universal_id::text,
    p.jersey_number::text,p.primary_position::text,p.secondary_position::text,a.approved_photo_url
  FROM public.players p
  JOIN swl_private.v59_fan_adult_authorization a ON a.player_id=p.id
  CROSS JOIN query q
  WHERE auth.uid() IS NOT NULL AND swl_private.v59_fan_can_list(p.id)
    AND (p_player_id IS NULL OR p.id=p_player_id)
    AND (p_team_id IS NULL OR EXISTS (SELECT FROM public.rosters r WHERE r.player_id=p.id
      AND r.team_id=p_team_id AND r.removed_at IS NULL))
    AND (p_player_id IS NOT NULL OR p_team_id IS NOT NULL OR length(q.term) BETWEEN 2 AND 100)
    AND (q.term='' OR (length(q.term) BETWEEN 2 AND 100 AND (
      (q.term ~ '^(swl-)?[0-9]+$'
        AND lower(p.universal_id::text)=CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END)
      OR strpos(lower(translate(concat_ws(' ',p.first_name,p.last_name),'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')),q.term)>0
      OR EXISTS (SELECT FROM public.rosters r JOIN public.teams t ON t.id=r.team_id
        WHERE r.player_id=p.id AND r.removed_at IS NULL
          AND (p_team_id IS NULL OR t.id=p_team_id)
          AND ((strpos(lower(translate(t.name,'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')),q.term)>0 OR
            (q.term ~ '^(swl-)?[0-9]+$' AND lower(to_jsonb(t)->>'team_code')=
              CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END)))))))
  ORDER BY lower(translate(concat_ws(' ',p.first_name,p.last_name),'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')),p.id
  LIMIT greatest(1,least(coalesce(p_limit,25),50)) OFFSET greatest(coalesce(p_offset,0),0)
$directory$;

CREATE OR REPLACE FUNCTION public.swl_v59_fan_team_search(p_term text)
RETURNS TABLE(id uuid,name text,province text,team_code text,logo_path text,logo_url text,primary_color text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $team$
  WITH q AS (SELECT lower(translate(btrim(coalesce(p_term,'')),'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')) AS term)
  SELECT t.id,t.name::text,to_jsonb(t)->>'province',to_jsonb(t)->>'team_code',
    to_jsonb(t)->>'logo_path',to_jsonb(t)->>'logo_url',to_jsonb(t)->>'primary_color'
  FROM public.teams t CROSS JOIN q
  WHERE auth.uid() IS NOT NULL AND length(q.term) BETWEEN 2 AND 100
    AND (strpos(lower(translate(t.name,'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')),q.term)>0
      OR (q.term ~ '^(swl-)?[0-9]+$' AND lower(to_jsonb(t)->>'team_code')=
        CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END))
  ORDER BY lower(translate(t.name,'áéíóúüñÁÉÍÓÚÜÑ','aeiouunAEIOUUN')),t.id LIMIT 25
$team$;

DO $check$
DECLARE fn regprocedure;
BEGIN
  FOREACH fn IN ARRAY ARRAY['public.swl_v59_fan_team_search(text)'::regprocedure,
    'public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure]
  LOOP
    IF has_function_privilege('anon',fn,'EXECUTE')
      OR NOT has_function_privilege('authenticated',fn,'EXECUTE') THEN
      RAISE EXCEPTION 'PF_16_PERMISOS';
    END IF;
  END LOOP;
END
$check$;
-- 62_pf_inicio/instalacion.sql
CREATE OR REPLACE FUNCTION swl_private.v59_notice_start_guard() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF OLD.status='SCHEDULED' AND NEW.status='IN_PROGRESS' AND EXISTS(
   SELECT FROM public.swl_v56_challenges WHERE game_id=OLD.id AND status='ACCEPTED' AND scheduled_at>now()+interval '30 minutes'
 ) THEN RAISE EXCEPTION 'SWL_EARLY_START_APPROVAL_REQUIRED'; END IF;
 RETURN NEW;
END $$;
CREATE OR REPLACE FUNCTION swl_private.v59_notice_game() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE kind text; title text;
BEGIN
 IF NEW.status IS DISTINCT FROM OLD.status THEN
   CASE NEW.status
     WHEN 'IN_PROGRESS' THEN
       UPDATE swl_private.v59_notice_inbox n SET invalidated_at=now()
       WHERE n.kind='REMINDER' AND n.invalidated_at IS NULL AND
         (n.game_id=NEW.id OR EXISTS(SELECT FROM public.swl_v56_challenges c
            WHERE c.id=n.challenge_id AND c.game_id=NEW.id));
       kind:='START'; title:='Inició el partido';
     WHEN 'FINAL' THEN kind:='FINAL'; title:='Finalizó el partido';
     WHEN 'OFFICIAL' THEN kind:='OFFICIAL'; title:='Resultado oficial disponible';
     ELSE RETURN NEW;
   END CASE;
   PERFORM swl_private.v59_notice_emit(NEW.id||':'||kind,kind,title,
     'Consulta la pizarra del encuentro.',NEW.home_team_id,NEW.away_team_id,NEW.id,NULL);
 END IF;
 RETURN NEW;
END $$;

DO $check$
BEGIN
  IF has_function_privilege('authenticated','swl_private.v59_notice_start_guard()','EXECUTE')
     OR has_function_privilege('anon','swl_private.v59_notice_game()','EXECUTE') THEN
    RAISE EXCEPTION 'PF_21_PERMISOS';
  END IF;
END
$check$;
CREATE OR REPLACE FUNCTION public.swl_v59_notice_tick() RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE r record; processed integer:=0;
BEGIN
 FOR r IN SELECT n.*,c.home_team_id,c.away_team_id,c.game_id
   FROM swl_private.v59_notice_reminders n JOIN public.swl_v56_challenges c ON c.id=n.challenge
   LEFT JOIN public.swl_live_games g ON g.id=c.game_id
   WHERE NOT n.emitted AND n.due_at<=now() AND n.starts_at>now()
     AND c.status='ACCEPTED' AND c.scheduled_at=n.starts_at
     AND (c.game_id IS NULL OR g.status='SCHEDULED')
   ORDER BY n.due_at LIMIT 100 FOR UPDATE OF n SKIP LOCKED
 LOOP
   -- Serialize the eligibility check with the update that starts the game.
   -- A locked game is deferred to the next tick, including on rollback.
   IF r.game_id IS NOT NULL THEN
     PERFORM 1 FROM public.swl_live_games g
       WHERE g.id=r.game_id AND g.status='SCHEDULED' FOR SHARE SKIP LOCKED;
     IF NOT FOUND THEN CONTINUE; END IF;
   END IF;
   IF r.due_at >= now()-interval '5 minutes' THEN
     PERFORM swl_private.v59_notice_emit(r.challenge||':reminder:'||extract(epoch FROM r.starts_at)||':'||r.minutes,
       'REMINDER',CASE r.minutes WHEN 1440 THEN 'Partido en 24 horas' WHEN 60 THEN 'Partido en 1 hora'
         ELSE 'Partido en 15 minutos' END,'Consulta los datos de la Agenda.',
       r.home_team_id,r.away_team_id,r.game_id,r.challenge);
   END IF;
   UPDATE swl_private.v59_notice_reminders SET emitted=true WHERE challenge=r.challenge AND minutes=r.minutes;
   processed:=processed+1;
 END LOOP;
 RETURN processed;
END $$;


DO $post$
DECLARE signature text; rel text;
BEGIN
  IF pg_temp.pf_snapshot(false) IS DISTINCT FROM
     (SELECT digest FROM pg_temp.pf_consolidada_baseline) THEN
    RAISE EXCEPTION 'PF_CONSOLIDADA_DATOS_CAMBIARON';
  END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v56_set_position_values(uuid,text,text)'::regprocedure) IS DISTINCT FROM 'ce7eb1984b4418456cae3fea53ee70f7' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)'::regprocedure) IS DISTINCT FROM '892deeece3f410a5bb5721e49008687e' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure) IS DISTINCT FROM 'a61a830498915bb1e997608a278982ff' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_team_search(text)'::regprocedure) IS DISTINCT FROM '6f86131463eaeaae6f28d8c6481073e6' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_notice_start_guard()'::regprocedure) IS DISTINCT FROM 'fdc47761959fc3ce6ecaeb1152a9c565' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_notice_game()'::regprocedure) IS DISTINCT FROM '180aff7e4c2732100caaee8ccf1eefe1' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_notice_tick()'::regprocedure) IS DISTINCT FROM '361b4c3f3cc53e9b0c3751b18253831f'
  THEN RAISE EXCEPTION 'PF82_DEFINICION_FINAL_DIFERENTE'; END IF;
  IF pg_temp.pf_catalog() IS DISTINCT FROM (SELECT catalog FROM pg_temp.pf_consolidada_baseline) THEN
    RAISE EXCEPTION 'PF82_FUNCIONES_O_TRIGGERS_AJENOS_CAMBIARON';
  END IF;
  IF (SELECT jsonb_object_agg(p.oid,to_jsonb(ROW(p.proowner,p.proacl)))
        FROM pg_proc p WHERE p.oid=ANY(ARRAY['public.swl_v56_set_position_values(uuid,text,text)',
  'public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)',
  'public.swl_v59_fan_players(text,uuid,uuid,integer,integer)',
  'public.swl_v59_fan_team_search(text)',
  'swl_private.v59_notice_start_guard()',
  'swl_private.v59_notice_game()',
  'public.swl_v59_notice_tick()']::regprocedure[])) IS DISTINCT FROM
     (SELECT acl FROM pg_temp.pf_consolidada_baseline) THEN
    RAISE EXCEPTION 'PF_CONSOLIDADA_ACL_CAMBIARON';
  END IF;

  IF has_function_privilege('anon','public.swl_v59_notice_tick()','EXECUTE')
    OR has_function_privilege('authenticated','public.swl_v59_notice_tick()','EXECUTE')
    OR NOT has_function_privilege('service_role','public.swl_v59_notice_tick()','EXECUTE')
  THEN RAISE EXCEPTION 'PF_CONSOLIDADA_ACL_TICK'; END IF;

  FOREACH signature IN ARRAY ARRAY['public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text)',
  'public.swl_pf_link_request(text,text,uuid,uuid,uuid)',
  'public.swl_pf_publication(text,uuid,uuid,boolean,boolean,text)',
  'public.swl_pf_register_public_player(uuid,uuid,text,text,text,text,text,text,boolean,boolean,text)']::text[] LOOP
    IF to_regprocedure(signature) IS NULL THEN
      RAISE EXCEPTION 'PF_CONSOLIDADA_ESTADO_FINAL: %',signature;
    END IF;
IF NOT has_function_privilege('authenticated',signature,'EXECUTE')
       OR has_function_privilege('anon',signature,'EXECUTE')
       OR has_function_privilege('service_role',signature,'EXECUTE')
       OR NOT EXISTS (SELECT FROM pg_proc WHERE oid=signature::regprocedure
         AND prosecdef AND 'search_path=""'=ANY(proconfig))
    THEN RAISE EXCEPTION 'PF_CONSOLIDADA_RPC: %',signature; END IF;
  END LOOP;
  FOREACH rel IN ARRAY ARRAY['swl_private.pf_player_registration',
  'swl_private.pf_publication_audit',
  'swl_private.pf_link_request']::text[]
  LOOP
    IF NOT EXISTS (SELECT FROM pg_class WHERE oid=rel::regclass AND relrowsecurity)
       OR EXISTS (SELECT FROM unnest(ARRAY['anon','authenticated','service_role']) AS r
         WHERE has_table_privilege(r,rel,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'))
    THEN RAISE EXCEPTION 'PF_CONSOLIDADA_RLS: %',rel; END IF;
  END LOOP;
END
$post$;
DROP FUNCTION pg_temp.pf_snapshot(boolean);
DROP FUNCTION pg_temp.pf_catalog();

COMMIT;
