BEGIN;
SET LOCAL lock_timeout='5s';
CREATE FUNCTION swl_private.pf89_capture(g public.swl_live_games)
RETURNS void LANGUAGE sql SET search_path='' AS $cap$
  INSERT INTO swl_private.pf88_third_out(game_id,version,prior,runners,cursor_before)
  SELECT g.id,g.version+1,to_jsonb(g),
    (SELECT to_jsonb(r) FROM public.swl_v56_runner_identity r
     WHERE r.game_id=g.id AND r.game_version=g.version),
    (SELECT t.next_order FROM public.swl_game_batting_turns t WHERE t.game_id=g.id
     AND t.team_id=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END);
$cap$;
REVOKE ALL ON FUNCTION swl_private.pf89_capture(public.swl_live_games)
  FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.pf89_mark() RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $mark$
DECLARE before_outs int;
        added int;
BEGIN
  SELECT (prior->>'outs')::int INTO before_outs FROM swl_private.pf88_third_out
    WHERE game_id=NEW.game_id AND version=NEW.version;
  IF NOT FOUND THEN RETURN NEW; END IF;
  added := CASE NEW.event_type::text
    WHEN 'RUNNER_OUT' THEN 1 WHEN 'SACRIFICE_FLY' THEN 1
    WHEN 'STRIKE' THEN CASE WHEN NEW.event_data->'plate_appearance_completed'='true'::jsonb THEN 1 ELSE 0 END
    WHEN 'HIT' THEN coalesce((NEW.event_data->>'outs_added')::int,0)
    WHEN 'ERROR' THEN coalesce((NEW.event_data->>'outs_added')::int,0)
    ELSE 0 END;
  IF before_outs+added=3 THEN
    NEW.event_data := jsonb_set(NEW.event_data,'{third_out_undo_available}','true'::jsonb);
  ELSIF NEW.event_type::text <> 'OUT' THEN
    DELETE FROM swl_private.pf88_third_out WHERE game_id=NEW.game_id AND version=NEW.version;
  END IF;
  RETURN NEW;
END
$mark$;
REVOKE ALL ON FUNCTION swl_private.pf89_mark() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER swl_pf89_mark BEFORE INSERT ON public.swl_game_events
FOR EACH ROW WHEN (NEW.event_type::text IN ('ERROR','HIT','RUNNER_OUT','SACRIFICE_FLY','STRIKE'))
EXECUTE FUNCTION swl_private.pf89_mark();
DO $patch$
DECLARE target regprocedure; definition text; metadata jsonb;
BEGIN
  target := 'swl_private.pf88_restore_third_out(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$OR prior.outs <> 2$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$OR prior.outs <> 2$old$,$new$OR (prior.outs NOT BETWEEN 1 AND 2)$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'swl_private.pf88_restore_third_out(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  IF NOT FOUND OR pitch.outs<>1 OR pitch.strikes_out<>0 OR pitch.hits<>0 OR pitch.walks<>0
  THEN RAISE EXCEPTION 'PITCHING_STATS_MISMATCH'; END IF;
$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  IF NOT FOUND OR pitch.outs<>1 OR pitch.strikes_out<>0 OR pitch.hits<>0 OR pitch.walks<>0
  THEN RAISE EXCEPTION 'PITCHING_STATS_MISMATCH'; END IF;
$old$,$new$  IF NOT FOUND OR pitch.outs <> 3-prior.outs
     OR pitch.strikes_out <> (CASE WHEN e.event_type='STRIKE' THEN 1 ELSE 0 END)
     OR pitch.hits <> (CASE WHEN e.event_type='HIT' THEN 1 ELSE 0 END)
     OR pitch.walks<>0
  THEN RAISE EXCEPTION 'PITCHING_STATS_MISMATCH'; END IF;
$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'swl_private.pf88_restore_third_out(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$    home_innings=prior.home_innings,away_innings=prior.away_innings,$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$    home_innings=prior.home_innings,away_innings=prior.away_innings,$old$,$new$    home_innings=prior.home_innings,away_innings=prior.away_innings,
    home_hits=prior.home_hits,away_hits=prior.away_hits,
    home_errors=prior.home_errors,away_errors=prior.away_errors,$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'swl_private.pf88_restore_third_out(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$'reverts_type','OUT'$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$'reverts_type','OUT'$old$,$new$'reverts_type',e.event_type$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_v57_undo_last_out(uuid,bigint)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$   IF FOUND AND e.event_type='OUT' AND e.event_data->>'scope'='basic_counters'
       AND (e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
            OR g.status='FINAL') THEN
     RETURN swl_private.pf88_restore_third_out(g,e,v_actor);
   END IF;
 END IF;$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$   IF FOUND AND e.event_type='OUT' AND e.event_data->>'scope'='basic_counters'
       AND (e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
            OR g.status='FINAL') THEN
     RETURN swl_private.pf88_restore_third_out(g,e,v_actor);
   END IF;
 END IF;$old$,$new$   IF FOUND AND ((e.event_type='OUT' AND e.event_data->>'scope'='basic_counters')
       OR (e.event_type IN ('HIT','ERROR','RUNNER_OUT','SACRIFICE_FLY','STRIKE')
           AND e.event_data->'third_out_undo_available'='true'::jsonb))
       AND (e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
            OR g.status='FINAL') THEN
     RETURN swl_private.pf88_restore_third_out(g,e,v_actor);
   END IF;
 END IF;$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);$old$,$new$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  IF p_action IN ('RUNNER_OUT','SACRIFICE_FLY') AND g.outs=2 THEN
    PERFORM swl_private.pf89_capture(g);
  END IF;$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);$old$,$new$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 IF g.outs=2 THEN PERFORM swl_private.pf89_capture(g); END IF;$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_v57_defensive_error(uuid,bigint,text,uuid,jsonb)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);$old$,$new$ g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 IF g.outs>=1 THEN PERFORM swl_private.pf89_capture(g); END IF;$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_v56_record_plate_action(uuid,bigint,text,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  IF p_action = 'OUT' AND g.outs = 2 THEN$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF89_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  IF p_action = 'OUT' AND g.outs = 2 THEN$old$,$new$  IF (p_action = 'OUT' OR (p_action='STRIKE' AND g.strikes=2)) AND g.outs = 2 THEN$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF89_PERMISOS_DIFERENTES %', target; END IF;
END
$patch$;
COMMIT;
