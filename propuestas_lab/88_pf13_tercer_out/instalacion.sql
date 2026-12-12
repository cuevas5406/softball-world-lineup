BEGIN;
SET LOCAL lock_timeout='5s';
CREATE TABLE IF NOT EXISTS swl_private.pf88_third_out (
  game_id uuid NOT NULL REFERENCES public.swl_live_games(id) ON DELETE CASCADE,
  version bigint NOT NULL,
  prior jsonb NOT NULL,
  runners jsonb,
  cursor_before integer,
  PRIMARY KEY(game_id,version)
);
ALTER TABLE swl_private.pf88_third_out ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf88_third_out FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION swl_private.pf88_restore_third_out(
  g public.swl_live_games, e public.swl_game_events, actor uuid
) RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $restore$
DECLARE
  saved swl_private.pf88_third_out%ROWTYPE;
  prior public.swl_live_games%ROWTYPE;
  pitch public.swl_v56_pitching_events%ROWTYPE;
  team uuid;
BEGIN
  SELECT * INTO saved FROM swl_private.pf88_third_out WHERE game_id=g.id AND version=e.version;
  IF NOT FOUND THEN RAISE EXCEPTION 'THIRD_OUT_SNAPSHOT_UNAVAILABLE'; END IF;
  prior := jsonb_populate_record(NULL::public.swl_live_games,saved.prior);
  team := CASE WHEN prior.is_top THEN prior.away_team_id ELSE prior.home_team_id END;
  IF actor IS NULL OR prior.status <> 'IN_PROGRESS' OR prior.outs <> 2
     OR prior.version <> g.version-1 OR g.status NOT IN ('IN_PROGRESS','FINAL')
     OR g.swl_knockout_pending IS NOT NULL
     OR coalesce(g.swl_home_signed,false) OR coalesce(g.swl_away_signed,false)
     OR e.batting_team_id IS DISTINCT FROM team
     OR e.inning IS DISTINCT FROM prior.inning OR e.is_top IS DISTINCT FROM prior.is_top
     OR actor IS DISTINCT FROM e.actor_id
     OR actor IS DISTINCT FROM (CASE WHEN prior.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
     OR public.swl_can_manage_roster(team) IS DISTINCT FROM true
  THEN RAISE EXCEPTION 'THIRD_OUT_UNDO_NOT_ALLOWED' USING ERRCODE='42501'; END IF;
  SELECT * INTO pitch FROM public.swl_v56_pitching_events
  WHERE game_id=g.id AND version=e.version FOR UPDATE;
  IF NOT FOUND OR pitch.outs<>1 OR pitch.strikes_out<>0 OR pitch.hits<>0 OR pitch.walks<>0
  THEN RAISE EXCEPTION 'PITCHING_STATS_MISMATCH'; END IF;

  UPDATE public.swl_live_games SET
    inning=prior.inning,is_top=prior.is_top,status=prior.status,
    outs=prior.outs,balls=prior.balls,strikes=prior.strikes,
    bases_state=prior.bases_state,swl_base_players=prior.swl_base_players,
    swl_ghost_player=prior.swl_ghost_player,home_runs=prior.home_runs,away_runs=prior.away_runs,
    home_innings=prior.home_innings,away_innings=prior.away_innings,
    swl_finish_reason=prior.swl_finish_reason,swl_final_half_completed=prior.swl_final_half_completed,
    version=g.version+1,updated_at=now() WHERE id=g.id;
  DELETE FROM public.swl_v56_runner_identity WHERE game_id=g.id;
  IF saved.runners IS NOT NULL THEN
    INSERT INTO public.swl_v56_runner_identity
    SELECT * FROM jsonb_populate_record(NULL::public.swl_v56_runner_identity,
      saved.runners || jsonb_build_object('game_version',g.version+1));
  END IF;
  IF saved.cursor_before IS NULL THEN
    DELETE FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=team;
  ELSE
    UPDATE public.swl_game_batting_turns SET next_order=saved.cursor_before,updated_at=now()
    WHERE game_id=g.id AND team_id=team;
  END IF;
  DELETE FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=e.version;
  INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
  VALUES(g.id,actor,team,prior.inning,prior.is_top,'UNDO_OUT',
    jsonb_build_object('reverts_version',e.version,'previous_version',g.version,'reverts_type','OUT'),
    g.version+1);
  RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_OUT','outs',prior.outs);
END;
$restore$;
REVOKE ALL ON FUNCTION swl_private.pf88_restore_third_out(public.swl_live_games,public.swl_game_events,uuid)
  FROM PUBLIC, anon, authenticated, service_role;
DO $patch$
DECLARE
  rpc regprocedure;
  definition text;
  metadata jsonb;
BEGIN
  rpc := 'public.swl_v56_record_plate_action(uuid,bigint,text,uuid)'::regprocedure;
  definition := pg_get_functiondef(rpc);
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=rpc) <> 'cfd3ff4b731ba0343bacf24298ee94fe' OR cardinality(string_to_array(definition,$part$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);$part$)) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'PF88_CONTRATO_DIFERENTE %', rpc;
  END IF;
  SELECT to_jsonb(found_proc)-'prosrc' INTO STRICT metadata FROM pg_proc found_proc WHERE oid=rpc;
  EXECUTE replace(definition,$part$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);$part$,$part$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  IF p_action = 'OUT' AND g.outs = 2 THEN
    INSERT INTO swl_private.pf88_third_out (game_id, version, prior, runners, cursor_before)
    SELECT g.id, g.version+1, to_jsonb(g),
      (SELECT to_jsonb(r) FROM public.swl_v56_runner_identity r
        WHERE r.game_id=g.id AND r.game_version=g.version),
      (SELECT t.next_order FROM public.swl_game_batting_turns t WHERE t.game_id=g.id
        AND t.team_id=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END);
  END IF;$part$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(found_proc)-'prosrc' FROM pg_proc found_proc WHERE oid=rpc)
  THEN RAISE EXCEPTION 'PF88_PERMISOS_DIFERENTES %', rpc; END IF;

  rpc := 'public.swl_v56_record_plate_action(uuid,bigint,text,uuid)'::regprocedure;
  definition := pg_get_functiondef(rpc);
  IF cardinality(string_to_array(definition,$part$  perform public.swl_v56_close_after_play(g);$part$)) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'PF88_CONTRATO_DIFERENTE %', rpc;
  END IF;
  SELECT to_jsonb(found_proc)-'prosrc' INTO STRICT metadata FROM pg_proc found_proc WHERE oid=rpc;
  EXECUTE replace(definition,$part$  perform public.swl_v56_close_after_play(g);$part$,$part$  perform public.swl_v56_close_after_play(g);
  IF p_action='OUT' AND g.outs=2 THEN
    UPDATE public.swl_game_events e
      SET event_data=jsonb_set(e.event_data,'{third_out_undo_available}','true'::jsonb)
      WHERE e.game_id=g.id AND e.version=g.version+1 AND e.event_type='OUT'
        AND e.event_data->>'scope'='basic_counters';
  END IF;$part$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(found_proc)-'prosrc' FROM pg_proc found_proc WHERE oid=rpc)
  THEN RAISE EXCEPTION 'PF88_PERMISOS_DIFERENTES %', rpc; END IF;

  rpc := 'public.swl_v57_undo_last_out(uuid,bigint)'::regprocedure;
  definition := pg_get_functiondef(rpc);
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=rpc) <> 'd44045a26e19a6d5345d541796d01c57' OR cardinality(string_to_array(definition,$part$ IF v_actor IS NULL OR g.status<>'IN_PROGRESS' OR g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'GAME_STATE_CHANGED'; END IF;$part$)) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'PF88_CONTRATO_DIFERENTE %', rpc;
  END IF;
  SELECT to_jsonb(found_proc)-'prosrc' INTO STRICT metadata FROM pg_proc found_proc WHERE oid=rpc;
  EXECUTE replace(definition,$part$ IF v_actor IS NULL OR g.status<>'IN_PROGRESS' OR g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'GAME_STATE_CHANGED'; END IF;$part$,$part$ IF g.version IS NOT DISTINCT FROM p_expected_version THEN
   SELECT * INTO e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
   IF FOUND AND e.event_type='OUT' AND e.event_data->>'scope'='basic_counters'
       AND (e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
            OR g.status='FINAL') THEN
     RETURN swl_private.pf88_restore_third_out(g,e,v_actor);
   END IF;
 END IF;
 IF v_actor IS NULL OR g.status<>'IN_PROGRESS' OR g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'GAME_STATE_CHANGED'; END IF;$part$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(found_proc)-'prosrc' FROM pg_proc found_proc WHERE oid=rpc)
  THEN RAISE EXCEPTION 'PF88_PERMISOS_DIFERENTES %', rpc; END IF;
END
$patch$;
COMMIT;
