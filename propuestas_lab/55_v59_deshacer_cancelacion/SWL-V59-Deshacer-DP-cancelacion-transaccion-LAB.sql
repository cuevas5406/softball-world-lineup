-- SWL LAB wgeziptdoabyicufnrfk. Pendiente de autorización.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL search_path = pg_catalog;

DO $swl_check$
BEGIN
  IF (SELECT md5(prosrc) FROM pg_catalog.pg_proc
      WHERE oid=to_regprocedure('public.swl_v57_undo_last_out(uuid,bigint)'))
     IS DISTINCT FROM 'b286f7e1d71e80479d43fc920a3a10a9'
     OR (SELECT md5(prosrc) FROM pg_catalog.pg_proc
         WHERE oid=to_regprocedure('swl_private.v57_undo_dp(public.swl_live_games,public.swl_game_events,uuid)'))
     IS DISTINCT FROM '536251f624b506e6352e79eda7d6c1c8' THEN
    RAISE EXCEPTION 'SWL_DP_UNDO_FUNCTION_FINGERPRINT_MISMATCH';
  END IF;
END;
$swl_check$;

DO $swl_guard$
BEGIN
  IF (SELECT md5(prosrc) FROM pg_catalog.pg_proc
      WHERE oid=to_regprocedure('public.swl_v57_cancel_game(uuid,bigint,text)'))
      IS DISTINCT FROM '336bb74366430e1d5653b95c13ce1472'
     OR NOT EXISTS (
       SELECT FROM pg_catalog.pg_constraint
       WHERE conrelid='public.swl_v57_cancel_decisions'::regclass
         AND contype='p' AND pg_get_constraintdef(oid)='PRIMARY KEY (game_id, version)'
     ) OR to_regprocedure('public.swl_v59_event_fielding(uuid,bigint)') IS NULL THEN
    RAISE EXCEPTION 'SWL_DP_UNDO_DEPENDENCY_MISMATCH';
  END IF;
END;
$swl_guard$;

CREATE OR REPLACE FUNCTION swl_private.v57_undo_dp(g public.swl_live_games, e public.swl_game_events, v_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE saved swl_private.v57_dp_undo_state%ROWTYPE;
 prior public.swl_live_games%ROWTYPE;
 credit public.swl_v56_pitching_events%ROWTYPE;
 team uuid;
BEGIN
 SELECT * INTO saved FROM swl_private.v57_dp_undo_state
 WHERE game_id=g.id AND version=e.version;
 IF NOT FOUND THEN RAISE EXCEPTION 'DP_UNDO_SNAPSHOT_UNAVAILABLE'; END IF;
 IF saved.snapshot_schema NOT IN (1,2)
  OR NOT (saved.prior ?& ARRAY['id','version','is_top','inning','outs','bases_state',
    'swl_base_players','home_runs','away_runs','balls','strikes'])
 THEN RAISE EXCEPTION 'DP_UNDO_SNAPSHOT_INVALID'; END IF;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,saved.prior);
 IF prior.id IS DISTINCT FROM g.id OR prior.version IS DISTINCT FROM e.version-1
 THEN RAISE EXCEPTION 'DP_UNDO_SNAPSHOT_INVALID'; END IF;
 team:=CASE WHEN prior.is_top THEN prior.away_team_id ELSE prior.home_team_id END;
 IF v_actor IS NULL OR g.status NOT IN ('IN_PROGRESS','FINAL')
 OR coalesce(g.swl_home_signed,false) OR coalesce(g.swl_away_signed,false)
 OR e.batting_team_id IS DISTINCT FROM team
 OR v_actor IS DISTINCT FROM (CASE WHEN prior.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(team) IS DISTINCT FROM true THEN
   RAISE EXCEPTION 'DP_UNDO_NOT_ALLOWED' USING ERRCODE='42501';
 END IF;
 IF g.swl_knockout_pending IS NOT NULL
 THEN RAISE EXCEPTION 'KNOCKOUT_DECISION_PENDING'; END IF;
 SELECT * INTO credit FROM public.swl_v56_pitching_events
 WHERE game_id=g.id AND version=e.version FOR UPDATE;
 IF NOT FOUND OR credit.outs<>2 OR credit.pitcher_id::text IS DISTINCT FROM e.event_data->>'pitcher_id' THEN
   RAISE EXCEPTION 'PITCHING_STATS_MISMATCH';
 END IF;
 UPDATE public.swl_live_games SET
   inning=prior.inning,is_top=prior.is_top,status=prior.status,
   outs=prior.outs,balls=prior.balls,strikes=prior.strikes,
   bases_state=prior.bases_state,swl_base_players=prior.swl_base_players,
   swl_ghost_player=prior.swl_ghost_player,home_runs=prior.home_runs,away_runs=prior.away_runs,
   home_innings=prior.home_innings,away_innings=prior.away_innings,
   swl_finish_reason=prior.swl_finish_reason,
   swl_final_half_completed=prior.swl_final_half_completed,
   version=g.version+1,updated_at=now() WHERE id=g.id;
 DELETE FROM public.swl_v56_runner_identity WHERE game_id=g.id;
 IF saved.runner_identity IS NOT NULL THEN
   INSERT INTO public.swl_v56_runner_identity
   SELECT * FROM jsonb_populate_record(NULL::public.swl_v56_runner_identity,
     saved.runner_identity || jsonb_build_object('game_version',g.version+1));
 END IF;
 IF saved.cursor_before IS NULL THEN
   DELETE FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=team;
 ELSE
   UPDATE public.swl_game_batting_turns SET next_order=saved.cursor_before,updated_at=now()
   WHERE game_id=g.id AND team_id=team;
 END IF;
 DELETE FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=e.version;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,v_actor,team,prior.inning,prior.is_top,'UNDO_OUT',
   jsonb_build_object('reverts_version',e.version,'previous_version',g.version,
    'reverts_type','DOUBLE_PLAY','pitching_credit',to_jsonb(credit)),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_OUT','outs',prior.outs);
END;
$function$;

CREATE OR REPLACE FUNCTION public.swl_v57_undo_last_out(p_game_id uuid, p_expected_version bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE g public.swl_live_games%ROWTYPE; e public.swl_game_events%ROWTYPE; t integer; p public.swl_v56_pitching_events%ROWTYPE; v_actor uuid := (SELECT auth.uid()); v_team uuid;
BEGIN
 SELECT * INTO g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'GAME_NOT_FOUND'; END IF;
 IF v_actor IS NOT NULL AND g.version IS NOT DISTINCT FROM p_expected_version THEN
   -- Leer la última mutación deportiva, incluidos lanzamientos y reversiones.
   SELECT * INTO e FROM public.swl_game_events
    WHERE game_id=g.id AND version<=g.version ORDER BY version DESC LIMIT 1;
   IF FOUND AND e.event_type='DOUBLE_PLAY' AND (
     e.version=g.version OR (
       g.status='IN_PROGRESS'
       -- La auditoría tiene PK (game_id,version). Cada versión posterior
       -- debe corresponder a una solicitud o rechazo de cancelación.
       AND (SELECT count(*) FROM public.swl_v57_cancel_decisions d
            WHERE d.game_id=g.id AND d.version>e.version AND d.version<=g.version
              AND d.action IN ('CANCEL_REQUEST','CANCEL_REJECT'))=g.version-e.version
       AND NOT EXISTS (SELECT FROM public.swl_v56_match_decisions d
                       WHERE d.game_id=g.id AND d.version>e.version AND d.version<=g.version)
       AND NOT EXISTS (SELECT FROM public.swl_v56_pitcher_changes c
                       WHERE c.game_id=g.id AND c.version>e.version AND c.version<=g.version)
       AND NOT EXISTS (SELECT FROM public.swl_v56_pitching_events pe
                       WHERE pe.game_id=g.id AND pe.version>e.version AND pe.version<=g.version)
     )
   ) THEN
     RETURN swl_private.v57_undo_dp(g,e,v_actor);
   END IF;
 END IF;
 IF v_actor IS NULL OR g.status<>'IN_PROGRESS' OR g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'GAME_STATE_CHANGED'; END IF;
 v_team:=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END;
 IF v_actor IS DISTINCT FROM (CASE WHEN g.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(v_team) IS DISTINCT FROM true THEN
 RAISE EXCEPTION 'NOT_BATTING_MANAGER' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version FOR UPDATE;
 IF NOT FOUND OR e.event_type<>'OUT' OR e.event_data->>'scope'<>'basic_counters'
 OR e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
 OR g.outs NOT BETWEEN 1 AND 2 OR g.balls<>0 OR g.strikes<>0
 OR (e.event_data->>'batting_order') !~ '^[0-9]+$' THEN
 RAISE EXCEPTION 'ONLY_LAST_SIMPLE_OUT_CAN_BE_UNDONE'; END IF;
 SELECT next_order INTO t FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=v_team FOR UPDATE;
 IF t IS DISTINCT FROM (
   SELECT CASE WHEN (e.event_data->>'batting_order')::integer=jsonb_array_length(l.lineup)
   THEN 1 ELSE (e.event_data->>'batting_order')::integer+1 END
   FROM public.swl_game_lineups l WHERE l.game_id=g.id AND l.team_id=v_team
 ) THEN
 RAISE EXCEPTION 'BATTING_TURN_CHANGED'; END IF;
 SELECT * INTO p FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=g.version FOR UPDATE;
 IF NOT FOUND OR p.outs<>1 OR p.strikes_out<>0 OR p.hits<>0 OR p.walks<>0 THEN
 RAISE EXCEPTION 'PITCHING_STATS_MISMATCH'; END IF;
 UPDATE public.swl_live_games SET outs=g.outs-1,version=g.version+1,updated_at=now() WHERE id=g.id;
 UPDATE public.swl_game_batting_turns SET next_order=(e.event_data->>'batting_order')::integer,updated_at=now() WHERE game_id=g.id AND team_id=v_team;
 DELETE FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=g.version;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,v_actor,v_team,g.inning,g.is_top,'UNDO_OUT',jsonb_build_object('reverts_version',g.version,'previous_version',g.version,'restored_batting_order',(e.event_data->>'batting_order')::integer,'outs_before',g.outs,'outs_after',g.outs-1),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_OUT','outs',g.outs-1);
END $function$;

DO $swl_check$
BEGIN
  IF (SELECT md5(prosrc) FROM pg_catalog.pg_proc
      WHERE oid=to_regprocedure('public.swl_v57_undo_last_out(uuid,bigint)'))
     IS DISTINCT FROM 'd44045a26e19a6d5345d541796d01c57'
     OR (SELECT md5(prosrc) FROM pg_catalog.pg_proc
         WHERE oid=to_regprocedure('swl_private.v57_undo_dp(public.swl_live_games,public.swl_game_events,uuid)'))
     IS DISTINCT FROM '9d27a1d22431333ece2039a25c01a28f' THEN
    RAISE EXCEPTION 'SWL_DP_UNDO_FUNCTION_FINGERPRINT_MISMATCH';
  END IF;
END;
$swl_check$;

COMMIT;
