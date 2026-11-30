-- Propuesta para LAB wgeziptdoabyicufnrfk. Requiere autorización expresa.
-- Solo modifica la definición de la RPC existente. No modifica ningún partido.
BEGIN;
SET LOCAL search_path = public, extensions;

SET LOCAL lock_timeout = '5s';
LOCK TABLE public.swl_live_games,
  public.swl_game_events,
  public.swl_game_lineups,
  public.swl_game_batting_turns,
  public.swl_v56_pitching_events,
  public.swl_v56_pitcher_changes,
  public.swl_v56_runner_identity,
  public.swl_v56_match_decisions,
  public.swl_v57_cancel_decisions,
  swl_private.v57_participation,
  swl_private.v57_dp_undo_state,
  swl_private.v57_knockout_audit IN SHARE ROW EXCLUSIVE MODE;
CREATE TEMP VIEW ghost_existing_state AS
SELECT 'public.swl_live_games' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_live_games r
UNION ALL
SELECT 'public.swl_game_events' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_game_events r
UNION ALL
SELECT 'public.swl_game_lineups' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_game_lineups r
UNION ALL
SELECT 'public.swl_game_batting_turns' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_game_batting_turns r
UNION ALL
SELECT 'public.swl_v56_pitching_events' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_v56_pitching_events r
UNION ALL
SELECT 'public.swl_v56_pitcher_changes' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_v56_pitcher_changes r
UNION ALL
SELECT 'public.swl_v56_runner_identity' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_v56_runner_identity r
UNION ALL
SELECT 'public.swl_v56_match_decisions' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_v56_match_decisions r
UNION ALL
SELECT 'public.swl_v57_cancel_decisions' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM public.swl_v57_cancel_decisions r
UNION ALL
SELECT 'swl_private.v57_participation' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM swl_private.v57_participation r
UNION ALL
SELECT 'swl_private.v57_dp_undo_state' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM swl_private.v57_dp_undo_state r
UNION ALL
SELECT 'swl_private.v57_knockout_audit' AS relation, count(*) AS rows, md5(coalesce(string_agg(md5(to_jsonb(r)::text), '' ORDER BY md5(to_jsonb(r)::text)), '')) AS fingerprint FROM swl_private.v57_knockout_audit r;
CREATE TEMP TABLE ghost_existing_before ON COMMIT DROP AS
  SELECT * FROM pg_temp.ghost_existing_state;
DO $preflight$
BEGIN
  IF (SELECT count(*) FROM public.swl_live_games WHERE game_pin='SWL-978354') <> 1
  THEN RAISE EXCEPTION 'GHOST_PROTECTED_GAME_MISSING'; END IF;
END;
$preflight$;

DO $patch$
DECLARE
  rpc regprocedure := 'public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)'::regprocedure;
  original_metadata jsonb;
  original text := pg_get_functiondef(rpc);
  tie_condition constant text := ' or g.home_runs <> g.away_runs';
  old_message constant text :=
    'El corredor fantasma requiere entradas extras, marcador empatado y segunda libre.';
  new_message constant text :=
    'El corredor fantasma requiere el inicio de una media entrada extra y bases vacías.';
  patched text;
BEGIN
  IF md5(original) IS DISTINCT FROM '51928fc6375b8cbf270bf0b7ae4f5866' THEN
    RAISE EXCEPTION 'GHOST_RPC_FINGERPRINT_MISMATCH';
  END IF;
  IF (length(original) - length(replace(original, tie_condition, ''))) <> length(tie_condition)
     OR (length(original) - length(replace(original, old_message, ''))) <> length(old_message)
     OR position('or g.inning <= g.swl_regulation_innings' || tie_condition IN original) = 0 THEN
    RAISE EXCEPTION 'GHOST_RPC_PATCH_TARGET_MISMATCH';
  END IF;
  SELECT to_jsonb(p) - 'prosrc' INTO STRICT original_metadata
    FROM pg_proc p WHERE p.oid = rpc;
  patched := replace(replace(original, tie_condition, ''), old_message, new_message);
  EXECUTE patched;
  IF pg_get_functiondef(rpc) IS DISTINCT FROM patched
     OR (SELECT to_jsonb(p) - 'prosrc' FROM pg_proc p WHERE p.oid = rpc)
        IS DISTINCT FROM original_metadata THEN
    RAISE EXCEPTION 'GHOST_RPC_PATCH_VERIFICATION_FAILED';
  END IF;
END
$patch$;

SAVEPOINT ghost_tests;

DO $tests$
DECLARE
  home_manager uuid := gen_random_uuid();
  away_manager uuid := gen_random_uuid();
  unrelated uuid := gen_random_uuid();
  home_team uuid := gen_random_uuid();
  away_team uuid := gen_random_uuid();
  home_runner uuid := gen_random_uuid();
  away_runner uuid := gen_random_uuid();
  game uuid;
  pin text;
  code_home text;
  code_away text;
  actor uuid;
  opponent uuid;
  runner uuid;
  scenario record;
  prior public.swl_live_games;
  after_play public.swl_live_games;
  live_state jsonb;
  sequence_target record;
  restart_at bigint;
  action text := 'preparación';
  completed integer := 0;
  label text := 'FIXTURE';
BEGIN
  -- RESTART es transaccional. Las llamadas a nextval de las pruebas ocurren
  -- sobre la secuencia reiniciada dentro del punto de guardado.
  FOR sequence_target IN SELECT * FROM (VALUES
    ('public.swl_game_events'), ('public.swl_v56_match_decisions')
  ) s(relation) LOOP
    EXECUTE format('SELECT coalesce(max(id),0)+1 FROM %s', sequence_target.relation)
      INTO restart_at;
    EXECUTE format('ALTER SEQUENCE %s RESTART WITH %s',
      pg_get_serial_sequence(sequence_target.relation,'id')::regclass,restart_at);
  END LOOP;

  INSERT INTO auth.users(id) VALUES(home_manager),(away_manager),(unrelated);
  SELECT code INTO STRICT code_home FROM (
    SELECT 'SWL-'||i AS code FROM generate_series(999999,999900,-1) i
    EXCEPT SELECT team_code FROM public.teams
  ) available LIMIT 1;
  SELECT code INTO STRICT code_away FROM (
    SELECT 'SWL-'||i AS code FROM generate_series(999999,999900,-1) i
    EXCEPT SELECT team_code FROM public.teams
    EXCEPT SELECT code_home
  ) available LIMIT 1;
  INSERT INTO public.teams(id,name,province,team_code,created_by) VALUES
    (home_team,'SWL prueba local','Prueba',code_home,home_manager),
    (away_team,'SWL prueba visitante','Prueba',code_away,away_manager);
  INSERT INTO public.team_admins(team_id,user_id)
    VALUES(home_team,home_manager),(away_team,away_manager);
  SELECT code INTO STRICT code_home FROM (
    SELECT 'SWL-'||i AS code FROM generate_series(9999,9900,-1) i
    EXCEPT SELECT universal_id FROM public.players
  ) available LIMIT 1;
  SELECT code INTO STRICT code_away FROM (
    SELECT 'SWL-'||i AS code FROM generate_series(9999,9900,-1) i
    EXCEPT SELECT universal_id FROM public.players
    EXCEPT SELECT code_home
  ) available LIMIT 1;
  INSERT INTO public.players(id,universal_id,first_name,last_name) VALUES
    (home_runner,code_home,'Corredor','Local'),(away_runner,code_away,'Corredor','Visitante');
  INSERT INTO public.rosters(team_id,player_id) VALUES(home_team,home_runner),(away_team,away_runner);

  FOR scenario IN SELECT * FROM (VALUES
    ('ALTA_EMPATE',true,3,3), ('ALTA_VENTAJA',true,3,5), ('ALTA_DESVENTAJA',true,5,3),
    ('BAJA_EMPATE',false,3,3), ('BAJA_VENTAJA_SINTETICA',false,5,3),
    ('BAJA_DESVENTAJA_SWL_978354',false,3,5)
  ) cases(code,top_half,h,a) LOOP
    label := scenario.code;
    action := 'inicializar partido temporal';
    SELECT candidate INTO STRICT pin FROM (
      SELECT 'SWL-'||i AS candidate FROM generate_series(999999,999900,-1) i
      EXCEPT SELECT game_pin FROM public.swl_live_games
    ) available LIMIT 1;
    actor := CASE WHEN scenario.top_half THEN away_manager ELSE home_manager END;
    opponent := CASE WHEN scenario.top_half THEN home_manager ELSE away_manager END;
    runner := CASE WHEN scenario.top_half THEN away_runner ELSE home_runner END;
    INSERT INTO public.swl_live_games(game_pin,status,home_team_id,away_team_id,created_by,
      home_manager_id,away_manager_id,inning,is_top,home_runs,away_runs,home_innings,away_innings,
      version,swl_regulation_innings,swl_allow_roster_ghost,swl_knockout_mode)
    VALUES(pin,'IN_PROGRESS',home_team,away_team,home_manager,home_manager,away_manager,7,
      scenario.top_half,scenario.h,scenario.a,jsonb_build_array(scenario.h,0,0,0,0,0,0),
      jsonb_build_array(scenario.a,0,0,0,0,0,0),0,6,true,'AUTO')
    RETURNING * INTO prior;
    game := prior.id;
    INSERT INTO public.swl_game_batting_turns(game_id,team_id,next_order)
      VALUES(game,home_team,3),(game,away_team,4);

    action := 'permisos anónimo, rival y usuario ajeno';
    SET LOCAL ROLE anon;
    BEGIN
      PERFORM public.swl_v56_special_play(game,0,'GHOST_RUNNER',NULL,jsonb_build_object('player_id',runner));
      RAISE EXCEPTION 'GHOST_ANON_ACCEPTED';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    SET LOCAL ROLE authenticated;
    PERFORM set_config('request.jwt.claim.sub',opponent::text,true);
    BEGIN
      PERFORM public.swl_v56_special_play(game,0,'GHOST_RUNNER',NULL,jsonb_build_object('player_id',runner));
      RAISE EXCEPTION 'GHOST_OPPONENT_ACCEPTED';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claim.sub',unrelated::text,true);
    BEGIN
      PERFORM public.swl_v56_special_play(game,0,'GHOST_RUNNER',NULL,jsonb_build_object('player_id',runner));
      RAISE EXCEPTION 'GHOST_UNRELATED_ACCEPTED';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    action := 'rechazo de versión y colocación oficial';
    PERFORM set_config('request.jwt.claim.sub',actor::text,true);
    BEGIN
      PERFORM public.swl_v56_special_play(game,-1,'GHOST_RUNNER',NULL,jsonb_build_object('player_id',runner));
      RAISE EXCEPTION 'GHOST_STALE_ACCEPTED';
    EXCEPTION WHEN raise_exception THEN
      IF SQLERRM <> 'El partido o la versión cambió antes de anotar.' THEN RAISE; END IF;
    END;
    PERFORM public.swl_v56_special_play(game,0,'GHOST_RUNNER',NULL,jsonb_build_object('player_id',runner));

    action := 'comprobar estado deportivo y evento único';
    RESET ROLE;
    SELECT * INTO STRICT after_play FROM public.swl_live_games WHERE id=game;
    live_state := to_jsonb(after_play);
    IF (live_state - ARRAY['version','updated_at','bases_state','swl_base_players','swl_ghost_player',
                           'status','swl_finish_reason'])
       IS DISTINCT FROM (to_jsonb(prior) - ARRAY['version','updated_at','bases_state','swl_base_players',
                           'swl_ghost_player','status','swl_finish_reason'])
       OR after_play.version <> 1
       OR after_play.bases_state IS DISTINCT FROM '{"first":false,"second":true,"third":false}'::jsonb
       OR after_play.swl_base_players IS DISTINCT FROM ARRAY[NULL,runner,NULL]::uuid[]
       OR after_play.swl_ghost_player IS DISTINCT FROM runner
       OR (SELECT count(*) FROM public.swl_game_events WHERE game_id=game) <> 1
       OR NOT EXISTS (SELECT FROM public.swl_game_events WHERE game_id=game AND version=1
                      AND event_type='GHOST_RUNNER' AND actor_id=actor
                      AND inning=7 AND is_top=scenario.top_half)
       OR EXISTS (SELECT FROM public.swl_v56_pitching_events WHERE game_id=game
                    AND (outs<>0 OR hits<>0 OR walks<>0 OR strikes_out<>0
                         OR coalesce((to_jsonb(swl_v56_pitching_events)->>'pitch_count')::int,0)<>0))
       OR (SELECT jsonb_object_agg(team_id,next_order) FROM public.swl_game_batting_turns WHERE game_id=game)
            IS DISTINCT FROM jsonb_build_object(home_team::text,3,away_team::text,4) THEN
      RAISE EXCEPTION 'GHOST_STATE_MISMATCH: %', live_state;
    END IF;

    action := 'comprobar cierre reglamentario';
    -- Un local ya en ventaja al terminar la alta de una entrada extra gana
    -- allí. La baja con ventaja previa se fabrica exclusivamente para probar
    -- la protección del cierre existente.
    IF label='BAJA_VENTAJA_SINTETICA' THEN
      IF after_play.status <> 'FINAL' OR after_play.swl_finish_reason IS DISTINCT FROM 'Final reglamentario'
         OR (SELECT count(*) FROM public.swl_v56_match_decisions d WHERE d.game_id=game AND d.action='AUTO') <> 1
      THEN RAISE EXCEPTION 'GHOST_SYNTHETIC_FINAL_MISMATCH: %', live_state; END IF;
    ELSIF after_play.status <> 'IN_PROGRESS' OR after_play.swl_finish_reason IS NOT NULL
       OR EXISTS (SELECT FROM public.swl_v56_match_decisions WHERE game_id=game)
       OR EXISTS (SELECT FROM swl_private.v57_knockout_audit WHERE game_id=game) THEN
      RAISE EXCEPTION 'GHOST_UNEXPECTED_CLOSURE: %', live_state;
    END IF;

    action := 'rechazo de duplicado';
    SET LOCAL ROLE authenticated;
    BEGIN
      PERFORM public.swl_v56_special_play(game,1,'GHOST_RUNNER',NULL,jsonb_build_object('player_id',runner));
      RAISE EXCEPTION 'GHOST_DUPLICATE_ACCEPTED';
    EXCEPTION WHEN raise_exception THEN
      IF SQLERRM <> (CASE WHEN label='BAJA_VENTAJA_SINTETICA'
        THEN 'El partido o la versión cambió antes de anotar.'
        ELSE 'El corredor fantasma requiere el inicio de una media entrada extra y bases vacías.' END)
      THEN RAISE; END IF;
    END;
    RESET ROLE;
    IF label<>'BAJA_VENTAJA_SINTETICA' THEN
      -- Simular bases vacías nuevamente en la misma media entrada para
      -- comprobar la barrera histórica, además de la barrera de ocupación.
      UPDATE public.swl_live_games SET bases_state='{"first":false,"second":false,"third":false}',
        swl_base_players=ARRAY[NULL,NULL,NULL]::uuid[] WHERE id=game;
      SET LOCAL ROLE authenticated;
      BEGIN
        PERFORM public.swl_v56_special_play(game,1,'GHOST_RUNNER',NULL,jsonb_build_object('player_id',runner));
        RAISE EXCEPTION 'GHOST_HISTORY_DUPLICATE_ACCEPTED';
      EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Ya se colocó un corredor fantasma en esta media entrada.' THEN RAISE; END IF;
      END;
      RESET ROLE;
    END IF;
    completed := completed+1;
    RAISE NOTICE '% aprobado (%/6)',label,completed;
  END LOOP;
  IF completed<>6 THEN RAISE EXCEPTION 'GHOST_TESTS_INCOMPLETE'; END IF;
EXCEPTION WHEN OTHERS THEN
  RAISE EXCEPTION USING ERRCODE=SQLSTATE,
    MESSAGE=format('Corredor fantasma [%s], %s/6 aprobados, operación %s: %s',
      label,completed,action,SQLERRM);
END;
$tests$;

ROLLBACK TO SAVEPOINT ghost_tests;
RELEASE SAVEPOINT ghost_tests;

DO $verify$
BEGIN
  IF EXISTS (SELECT * FROM pg_temp.ghost_existing_state EXCEPT SELECT * FROM pg_temp.ghost_existing_before)
     OR EXISTS (SELECT * FROM pg_temp.ghost_existing_before EXCEPT SELECT * FROM pg_temp.ghost_existing_state)
  THEN RAISE EXCEPTION 'GHOST_EXISTING_GAMES_CHANGED'; END IF;
  RAISE NOTICE 'Conservación de partidos y datos relacionados: aprobada.';
END;
$verify$;
DROP VIEW pg_temp.ghost_existing_state;
COMMIT;
