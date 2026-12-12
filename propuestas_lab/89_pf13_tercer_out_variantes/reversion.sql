BEGIN;
SET LOCAL lock_timeout='5s';
DO $patch$
DECLARE target regprocedure; definition text; metadata jsonb;
BEGIN
  target := 'swl_private.pf88_restore_third_out(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$OR (prior.outs NOT BETWEEN 1 AND 2)$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$OR (prior.outs NOT BETWEEN 1 AND 2)$old$,$new$OR prior.outs <> 2$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'swl_private.pf88_restore_third_out(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  IF NOT FOUND OR pitch.outs <> 3-prior.outs
     OR pitch.strikes_out <> (CASE WHEN e.event_type='STRIKE' THEN 1 ELSE 0 END)
     OR pitch.hits <> (CASE WHEN e.event_type='HIT' THEN 1 ELSE 0 END)
     OR pitch.walks<>0
  THEN RAISE EXCEPTION 'PITCHING_STATS_MISMATCH'; END IF;
$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  IF NOT FOUND OR pitch.outs <> 3-prior.outs
     OR pitch.strikes_out <> (CASE WHEN e.event_type='STRIKE' THEN 1 ELSE 0 END)
     OR pitch.hits <> (CASE WHEN e.event_type='HIT' THEN 1 ELSE 0 END)
     OR pitch.walks<>0
  THEN RAISE EXCEPTION 'PITCHING_STATS_MISMATCH'; END IF;
$old$,$new$  IF NOT FOUND OR pitch.outs<>1 OR pitch.strikes_out<>0 OR pitch.hits<>0 OR pitch.walks<>0
  THEN RAISE EXCEPTION 'PITCHING_STATS_MISMATCH'; END IF;
$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'swl_private.pf88_restore_third_out(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$    home_innings=prior.home_innings,away_innings=prior.away_innings,
    home_hits=prior.home_hits,away_hits=prior.away_hits,
    home_errors=prior.home_errors,away_errors=prior.away_errors,$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$    home_innings=prior.home_innings,away_innings=prior.away_innings,
    home_hits=prior.home_hits,away_hits=prior.away_hits,
    home_errors=prior.home_errors,away_errors=prior.away_errors,$old$,$new$    home_innings=prior.home_innings,away_innings=prior.away_innings,$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'swl_private.pf88_restore_third_out(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$'reverts_type',e.event_type$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$'reverts_type',e.event_type$old$,$new$'reverts_type','OUT'$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_v57_undo_last_out(uuid,bigint)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$   IF FOUND AND ((e.event_type='OUT' AND e.event_data->>'scope'='basic_counters')
       OR (e.event_type IN ('HIT','ERROR','RUNNER_OUT','SACRIFICE_FLY','STRIKE')
           AND e.event_data->'third_out_undo_available'='true'::jsonb))
       AND (e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
            OR g.status='FINAL') THEN
     RETURN swl_private.pf88_restore_third_out(g,e,v_actor);
   END IF;
 END IF;$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$   IF FOUND AND ((e.event_type='OUT' AND e.event_data->>'scope'='basic_counters')
       OR (e.event_type IN ('HIT','ERROR','RUNNER_OUT','SACRIFICE_FLY','STRIKE')
           AND e.event_data->'third_out_undo_available'='true'::jsonb))
       AND (e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
            OR g.status='FINAL') THEN
     RETURN swl_private.pf88_restore_third_out(g,e,v_actor);
   END IF;
 END IF;$old$,$new$   IF FOUND AND e.event_type='OUT' AND e.event_data->>'scope'='basic_counters'
       AND (e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
            OR g.status='FINAL') THEN
     RETURN swl_private.pf88_restore_third_out(g,e,v_actor);
   END IF;
 END IF;$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  IF p_action IN ('RUNNER_OUT','SACRIFICE_FLY') AND g.outs=2 THEN
    PERFORM swl_private.pf89_capture(g);
  END IF;$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  IF p_action IN ('RUNNER_OUT','SACRIFICE_FLY') AND g.outs=2 THEN
    PERFORM swl_private.pf89_capture(g);
  END IF;$old$,$new$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 IF g.outs=2 THEN PERFORM swl_private.pf89_capture(g); END IF;$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 IF g.outs=2 THEN PERFORM swl_private.pf89_capture(g); END IF;$old$,$new$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_v57_defensive_error(uuid,bigint,text,uuid,jsonb)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 IF g.outs>=1 THEN PERFORM swl_private.pf89_capture(g); END IF;$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 IF g.outs>=1 THEN PERFORM swl_private.pf89_capture(g); END IF;$old$,$new$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_v56_record_plate_action(uuid,bigint,text,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  IF (p_action = 'OUT' OR (p_action='STRIKE' AND g.strikes=2)) AND g.outs = 2 THEN$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  IF (p_action = 'OUT' OR (p_action='STRIKE' AND g.strikes=2)) AND g.outs = 2 THEN$old$,$new$  IF p_action = 'OUT' AND g.outs = 2 THEN$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
END
$patch$;
DROP TRIGGER swl_pf89_mark ON public.swl_game_events;
DROP FUNCTION swl_private.pf89_mark();
DROP FUNCTION swl_private.pf89_capture(public.swl_live_games);
COMMIT;
