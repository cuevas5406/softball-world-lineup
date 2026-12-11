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
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v56_set_position_values(uuid,text,text)'::regprocedure) IS DISTINCT FROM 'ce7eb1984b4418456cae3fea53ee70f7' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)'::regprocedure) IS DISTINCT FROM '892deeece3f410a5bb5721e49008687e' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure) IS DISTINCT FROM 'a61a830498915bb1e997608a278982ff' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_team_search(text)'::regprocedure) IS DISTINCT FROM '6f86131463eaeaae6f28d8c6481073e6' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_notice_start_guard()'::regprocedure) IS DISTINCT FROM 'fdc47761959fc3ce6ecaeb1152a9c565' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_notice_game()'::regprocedure) IS DISTINCT FROM '180aff7e4c2732100caaee8ccf1eefe1' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_notice_tick()'::regprocedure) IS DISTINCT FROM '361b4c3f3cc53e9b0c3751b18253831f'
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
    IF to_regprocedure(signature) IS NULL THEN
      RAISE EXCEPTION 'PF_CONSOLIDADA_ESTADO_PREVIO: %',signature;
    END IF;
  END LOOP;
  IF NOT true THEN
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
SELECT pg_temp.pf_snapshot(true) AS digest, pg_temp.pf_catalog() AS catalog,
  (SELECT jsonb_object_agg(p.oid,to_jsonb(ROW(p.proowner,p.proacl)))
    FROM pg_proc p WHERE p.oid=ANY(ARRAY['public.swl_v56_set_position_values(uuid,text,text)',
  'public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)',
  'public.swl_v59_fan_players(text,uuid,uuid,integer,integer)',
  'public.swl_v59_fan_team_search(text)',
  'swl_private.v59_notice_start_guard()',
  'swl_private.v59_notice_game()',
  'public.swl_v59_notice_tick()']::regprocedure[])) AS acl;

-- 62_pf_inicio/reversion.sql
CREATE OR REPLACE FUNCTION swl_private.v59_notice_start_guard() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF OLD.status='SCHEDULED' AND NEW.status='IN_PROGRESS' AND EXISTS(
   SELECT FROM public.swl_v56_challenges WHERE game_id=OLD.id AND status='ACCEPTED' AND scheduled_at>now()
 ) THEN RAISE EXCEPTION 'SWL_EARLY_START_APPROVAL_REQUIRED'; END IF;
 RETURN NEW;
END $$;
CREATE OR REPLACE FUNCTION swl_private.v59_notice_game() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE kind text; title text;
BEGIN
 IF NEW.status IS DISTINCT FROM OLD.status THEN
   CASE NEW.status
     WHEN 'IN_PROGRESS' THEN kind:='START'; title:='Inició el partido';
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

-- 61_pf_busqueda/reversion.sql
CREATE OR REPLACE FUNCTION public.swl_v59_fan_players(
  p_term text DEFAULT NULL, p_player_id uuid DEFAULT NULL, p_team_id uuid DEFAULT NULL,
  p_limit integer DEFAULT 25, p_offset integer DEFAULT 0
)
RETURNS TABLE (id uuid, name text, code text, number text, primary_position text,
  secondary_position text, photo_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $directory$
  WITH query AS (SELECT lower(btrim(coalesce(p_term,''))) term)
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
      CASE WHEN q.term ~ '^(swl-)?[0-9]+$'
        THEN lower(p.universal_id::text)=CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END
        ELSE strpos(lower(concat_ws(' ',p.first_name,p.last_name)),q.term)>0 END
      OR EXISTS (SELECT FROM public.rosters r JOIN public.teams t ON t.id=r.team_id
        WHERE r.player_id=p.id AND r.removed_at IS NULL
          AND (p_team_id IS NULL OR t.id=p_team_id)
          AND (CASE WHEN q.term ~ '^(swl-)?[0-9]+$'
            THEN lower(to_jsonb(t)->>'team_code')=CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END
            ELSE strpos(lower(t.name),q.term)>0 END)))))
  ORDER BY lower(concat_ws(' ',p.first_name,p.last_name)),p.id
  LIMIT greatest(1,least(coalesce(p_limit,25),50)) OFFSET greatest(coalesce(p_offset,0),0)
$directory$;

CREATE OR REPLACE FUNCTION public.swl_v59_fan_team_search(p_term text)
RETURNS TABLE(id uuid,name text,province text,team_code text,logo_path text,logo_url text,primary_color text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $team$
  WITH q AS (SELECT lower(btrim(coalesce(p_term,''))) AS term)
  SELECT t.id,t.name::text,to_jsonb(t)->>'province',to_jsonb(t)->>'team_code',
    to_jsonb(t)->>'logo_path',to_jsonb(t)->>'logo_url',to_jsonb(t)->>'primary_color'
  FROM public.teams t CROSS JOIN q
  WHERE auth.uid() IS NOT NULL AND length(q.term) BETWEEN 2 AND 100
    AND CASE WHEN q.term ~ '^(swl-)?[0-9]+$'
      THEN lower(to_jsonb(t)->>'team_code')=CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END
      ELSE strpos(lower(t.name),q.term)>0 END
  ORDER BY lower(t.name),t.id LIMIT 25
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
-- 65_pf_visibilidad_alta/reversion.sql
DROP FUNCTION public.swl_pf_register_public_player(
  uuid,uuid,text,text,text,text,text,text,boolean,boolean,text);
-- 63_pf_visibilidad/reversion.sql
DROP FUNCTION public.swl_pf_publication(text,uuid,uuid,boolean,boolean,text);
-- Conservar autorizaciones, retiros y auditoría para respetar las decisiones ya registradas.
-- 64_pf_invitacion/reversion.sql
DROP FUNCTION public.swl_pf_link_request(text,text,uuid,uuid,uuid);
-- Elimina solicitudes no consumidas. Conserva vínculos y la auditoría oficial.
-- Conservar las solicitudes pendientes y su historial.
-- 60_pf_registro/reversion.sql
DROP FUNCTION public.swl_pf_register_and_sign(uuid,uuid,text,text,text,text,text,text);
-- Conservar recibos privados de altas ya aplicadas.
create or replace function public.swl_v56_set_position_values(
  p_player_id uuid, p_primary_position text, p_secondary_position text
) returns void
language plpgsql security invoker set search_path = ''
as $$
declare
  primary_pos text := upper(btrim(coalesce(p_primary_position,'')));
  secondary_pos text := nullif(upper(btrim(p_secondary_position)), '');
begin
  if primary_pos not in ('P','C','1B','2B','3B','SS','LF','CF','RF','SF','EP') then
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
      p_jersey_number => p_jersey_number, p_primary_position => p_primary_position,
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

DO $check$
BEGIN
  IF has_function_privilege('anon','public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)','EXECUTE')
    OR has_function_privilege('authenticated','public.swl_v56_set_position_values(uuid,text,text)','EXECUTE') THEN
    RAISE EXCEPTION 'PF_01_PERMISOS';
  END IF;
END
$check$;

DO $post$
DECLARE signature text; rel text;
BEGIN
  IF pg_temp.pf_snapshot(true) IS DISTINCT FROM
     (SELECT digest FROM pg_temp.pf_consolidada_baseline) THEN
    RAISE EXCEPTION 'PF_CONSOLIDADA_DATOS_CAMBIARON';
  END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v56_set_position_values(uuid,text,text)'::regprocedure) IS DISTINCT FROM 'aa93bde3907550afca291e3f6cf3aad6' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v56_register_player_positions(uuid,text,text,text,text,text,text)'::regprocedure) IS DISTINCT FROM '1664d0b2424853fb25c802e4f014eb30' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_players(text,uuid,uuid,integer,integer)'::regprocedure) IS DISTINCT FROM '229be05a16a987486e36a2044be602b4' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_fan_team_search(text)'::regprocedure) IS DISTINCT FROM '38029afcc98089cb3160f205392542a5' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_notice_start_guard()'::regprocedure) IS DISTINCT FROM '5162aada076c51c75ada23286460cf8d' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.v59_notice_game()'::regprocedure) IS DISTINCT FROM 'cc5a2ef1a80faf60ed62affc928adcf6' OR
     (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v59_notice_tick()'::regprocedure) IS DISTINCT FROM '4f75aa7175d2579ee963f0d0431ef01f'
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
    IF to_regprocedure(signature) IS NOT NULL THEN
      RAISE EXCEPTION 'PF_CONSOLIDADA_ESTADO_FINAL: %',signature;
    END IF;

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
