BEGIN;
SET LOCAL lock_timeout='5s';
DO $patch$
DECLARE
  rpc regprocedure;
  definition text;
  metadata jsonb;
BEGIN
  rpc := 'public.swl_v56_record_plate_action(uuid,bigint,text,uuid)'::regprocedure;
  definition := pg_get_functiondef(rpc);
  IF cardinality(string_to_array(definition,$part$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  IF p_action = 'OUT' AND g.outs = 2 THEN
    INSERT INTO swl_private.pf88_third_out (game_id, version, prior, runners, cursor_before)
    SELECT g.id, g.version+1, to_jsonb(g),
      (SELECT to_jsonb(r) FROM public.swl_v56_runner_identity r
        WHERE r.game_id=g.id AND r.game_version=g.version),
      (SELECT t.next_order FROM public.swl_game_batting_turns t WHERE t.game_id=g.id
        AND t.team_id=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END);
  END IF;$part$)) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'PF88_CONTRATO_DIFERENTE %', rpc;
  END IF;
  SELECT to_jsonb(found_proc)-'prosrc' INTO STRICT metadata FROM pg_proc found_proc WHERE oid=rpc;
  EXECUTE replace(definition,$part$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  IF p_action = 'OUT' AND g.outs = 2 THEN
    INSERT INTO swl_private.pf88_third_out (game_id, version, prior, runners, cursor_before)
    SELECT g.id, g.version+1, to_jsonb(g),
      (SELECT to_jsonb(r) FROM public.swl_v56_runner_identity r
        WHERE r.game_id=g.id AND r.game_version=g.version),
      (SELECT t.next_order FROM public.swl_game_batting_turns t WHERE t.game_id=g.id
        AND t.team_id=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END);
  END IF;$part$,$part$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);$part$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(found_proc)-'prosrc' FROM pg_proc found_proc WHERE oid=rpc)
  THEN RAISE EXCEPTION 'PF88_PERMISOS_DIFERENTES %', rpc; END IF;

  rpc := 'public.swl_v56_record_plate_action(uuid,bigint,text,uuid)'::regprocedure;
  definition := pg_get_functiondef(rpc);
  IF cardinality(string_to_array(definition,$part$  perform public.swl_v56_close_after_play(g);
  IF p_action='OUT' AND g.outs=2 THEN
    UPDATE public.swl_game_events e
      SET event_data=jsonb_set(e.event_data,'{third_out_undo_available}','true'::jsonb)
      WHERE e.game_id=g.id AND e.version=g.version+1 AND e.event_type='OUT'
        AND e.event_data->>'scope'='basic_counters';
  END IF;$part$)) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'PF88_CONTRATO_DIFERENTE %', rpc;
  END IF;
  SELECT to_jsonb(found_proc)-'prosrc' INTO STRICT metadata FROM pg_proc found_proc WHERE oid=rpc;
  EXECUTE replace(definition,$part$  perform public.swl_v56_close_after_play(g);
  IF p_action='OUT' AND g.outs=2 THEN
    UPDATE public.swl_game_events e
      SET event_data=jsonb_set(e.event_data,'{third_out_undo_available}','true'::jsonb)
      WHERE e.game_id=g.id AND e.version=g.version+1 AND e.event_type='OUT'
        AND e.event_data->>'scope'='basic_counters';
  END IF;$part$,$part$  perform public.swl_v56_close_after_play(g);$part$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(found_proc)-'prosrc' FROM pg_proc found_proc WHERE oid=rpc)
  THEN RAISE EXCEPTION 'PF88_PERMISOS_DIFERENTES %', rpc; END IF;

  rpc := 'public.swl_v57_undo_last_out(uuid,bigint)'::regprocedure;
  definition := pg_get_functiondef(rpc);
  IF cardinality(string_to_array(definition,$part$ IF g.version IS NOT DISTINCT FROM p_expected_version THEN
   SELECT * INTO e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
   IF FOUND AND e.event_type='OUT' AND e.event_data->>'scope'='basic_counters'
       AND (e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
            OR g.status='FINAL') THEN
     RETURN swl_private.pf88_restore_third_out(g,e,v_actor);
   END IF;
 END IF;
 IF v_actor IS NULL OR g.status<>'IN_PROGRESS' OR g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'GAME_STATE_CHANGED'; END IF;$part$)) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'PF88_CONTRATO_DIFERENTE %', rpc;
  END IF;
  SELECT to_jsonb(found_proc)-'prosrc' INTO STRICT metadata FROM pg_proc found_proc WHERE oid=rpc;
  EXECUTE replace(definition,$part$ IF g.version IS NOT DISTINCT FROM p_expected_version THEN
   SELECT * INTO e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
   IF FOUND AND e.event_type='OUT' AND e.event_data->>'scope'='basic_counters'
       AND (e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
            OR g.status='FINAL') THEN
     RETURN swl_private.pf88_restore_third_out(g,e,v_actor);
   END IF;
 END IF;
 IF v_actor IS NULL OR g.status<>'IN_PROGRESS' OR g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'GAME_STATE_CHANGED'; END IF;$part$,$part$ IF v_actor IS NULL OR g.status<>'IN_PROGRESS' OR g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'GAME_STATE_CHANGED'; END IF;$part$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(found_proc)-'prosrc' FROM pg_proc found_proc WHERE oid=rpc)
  THEN RAISE EXCEPTION 'PF88_PERMISOS_DIFERENTES %', rpc; END IF;
END
$patch$;
DROP FUNCTION swl_private.pf88_restore_third_out(public.swl_live_games,public.swl_game_events,uuid);
-- Preserve captured evidence for audit and a later reactivation.
COMMIT;
