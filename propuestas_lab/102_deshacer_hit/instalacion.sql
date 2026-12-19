-- CANDIDATA: no ejecutar en LAB ni producción sin autorización independiente.
-- Alcance: hits sin outs adicionales, sin cierre/decisión y en la misma media entrada.
BEGIN;
SET LOCAL lock_timeout='5s';

CREATE TABLE swl_private.pf102_hit_before (
  game_id uuid NOT NULL REFERENCES public.swl_live_games(id) ON DELETE CASCADE,
  version bigint NOT NULL,
  prior jsonb NOT NULL,
  runners jsonb,
  cursor_before integer, -- NULL means the v53 cursor did not exist yet.
  pitcher_id uuid NOT NULL,
  PRIMARY KEY(game_id,version)
);
ALTER TABLE swl_private.pf102_hit_before ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf102_hit_before FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.pf102_capture_hit(g public.swl_live_games)
RETURNS void LANGUAGE sql SET search_path='' AS $capture$
  INSERT INTO swl_private.pf102_hit_before(game_id,version,prior,runners,cursor_before,pitcher_id)
  SELECT g.id,g.version+1,to_jsonb(g),
    (SELECT to_jsonb(r) FROM public.swl_v56_runner_identity r
      WHERE r.game_id=g.id AND r.game_version=g.version),
    t.next_order,l.pitcher_id
  FROM public.swl_game_lineups l
  LEFT JOIN public.swl_game_batting_turns t ON t.game_id=l.game_id
    AND t.team_id=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END
  WHERE l.game_id=g.id AND l.team_id=CASE WHEN g.is_top THEN g.home_team_id ELSE g.away_team_id END
    AND (t.game_id IS NULL OR t.next_order IS NOT NULL) AND l.pitcher_id IS NOT NULL
    AND g.status='IN_PROGRESS' AND g.swl_finish_requested_by IS NULL
    AND g.swl_cancel_requested_by IS NULL AND g.swl_knockout_pending IS NULL
    AND NOT coalesce(g.swl_home_signed,false) AND NOT coalesce(g.swl_away_signed,false);
$capture$;
REVOKE ALL ON FUNCTION swl_private.pf102_capture_hit(public.swl_live_games) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.pf102_mark_hit(g public.swl_live_games)
RETURNS void LANGUAGE sql SET search_path='' AS $mark$
  UPDATE public.swl_game_events e
  SET event_data=jsonb_set(e.event_data,'{hit_undo_available}','true'::jsonb)
  FROM public.swl_live_games latest, swl_private.pf102_hit_before saved,
       public.swl_v56_pitching_events p
  WHERE latest.id=g.id AND latest.version=g.version+1
    AND latest.status='IN_PROGRESS' AND latest.inning=g.inning AND latest.is_top=g.is_top
    AND latest.outs=g.outs AND latest.swl_finish_requested_by IS NULL
    AND latest.swl_cancel_requested_by IS NULL AND latest.swl_knockout_pending IS NULL
    AND saved.game_id=g.id AND saved.version=latest.version
    AND e.game_id=g.id AND e.version=latest.version AND e.event_type='HIT'
    AND e.event_data->>'batter_base' IN ('1','2','3','4')
    AND coalesce(e.event_data->>'outs_added','0')='0'
    AND p.game_id=g.id AND p.version=latest.version AND p.pitcher_id=saved.pitcher_id
    AND p.outs=0 AND p.hits=1 AND p.walks=0 AND p.strikes_out=0;
$mark$;
REVOKE ALL ON FUNCTION swl_private.pf102_mark_hit(public.swl_live_games) FROM PUBLIC,anon,authenticated,service_role;

-- Capture before the existing lower-level hit RPC, after the current lock and authorization.
-- Preserve the installed function's owner, ACL, SECURITY DEFINER, signature and search_path.
DO $patch$
DECLARE target regprocedure := 'public.swl_v56_apply_hit(uuid,bigint,uuid,integer,integer,integer,integer)'::regprocedure;
 definition text; metadata jsonb;
BEGIN
  definition:=pg_get_functiondef(target);
  SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE oid=target;
  IF cardinality(string_to_array(definition,$anchor$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);$anchor$)) IS DISTINCT FROM 2
     OR cardinality(string_to_array(definition,$anchor$  return result;$anchor$)) IS DISTINCT FROM 2
     OR position('swl_v53_apply_hit_for_player' IN definition)=0
     OR position('swl_v56_close_after_play(g)' IN definition)=0 THEN
    RAISE EXCEPTION 'PF102_CONTRATO_HIT_DIFERENTE';
  END IF;
  definition:=replace(definition,$anchor$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);$anchor$,$anchor$  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  perform swl_private.pf102_capture_hit(g);$anchor$);
  definition:=replace(definition,$anchor$  return result;$anchor$,$anchor$  perform swl_private.pf102_mark_hit(g);
  return result;$anchor$);
  EXECUTE definition;
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid=target)
  THEN RAISE EXCEPTION 'PF102_METADATOS_DIFERENTES'; END IF;
END
$patch$;

CREATE FUNCTION public.swl_v59_undo_last_hit(p_game_id uuid,p_expected_version bigint)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $undo$
DECLARE
  g public.swl_live_games%ROWTYPE;
  e public.swl_game_events%ROWTYPE;
  saved swl_private.pf102_hit_before%ROWTYPE;
  prior public.swl_live_games%ROWTYPE;
  pitch public.swl_v56_pitching_events%ROWTYPE;
  actor uuid := (SELECT auth.uid());
  team uuid;
  cursor_now integer;
  cursor_expected integer;
BEGIN
  SELECT * INTO g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
  IF NOT FOUND OR actor IS NULL OR g.version IS DISTINCT FROM p_expected_version
    OR g.status IS DISTINCT FROM 'IN_PROGRESS' OR g.swl_cancel_requested_by IS NOT NULL
    OR g.swl_finish_requested_by IS NOT NULL OR g.swl_knockout_pending IS NOT NULL
    OR coalesce(g.swl_home_signed,false) OR coalesce(g.swl_away_signed,false)
  THEN RAISE EXCEPTION 'HIT_UNDO_STATE_CHANGED'; END IF;
  team:=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END;
  IF actor IS DISTINCT FROM (CASE WHEN g.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
    OR public.swl_can_manage_roster(team) IS DISTINCT FROM true
  THEN RAISE EXCEPTION 'HIT_UNDO_NOT_ALLOWED' USING ERRCODE='42501'; END IF;
  SELECT * INTO e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version FOR UPDATE;
  IF NOT FOUND OR e.event_type IS DISTINCT FROM 'HIT'
    OR e.event_data->'hit_undo_available' IS DISTINCT FROM 'true'::jsonb
    OR coalesce(e.event_data->>'outs_added','0')<>'0'
    OR coalesce(e.event_data->>'batter_base','') NOT IN ('1','2','3','4')
    OR e.actor_id IS DISTINCT FROM actor OR e.batting_team_id IS DISTINCT FROM team
    OR e.inning IS DISTINCT FROM g.inning OR e.is_top IS DISTINCT FROM g.is_top
  THEN RAISE EXCEPTION 'HIT_UNDO_EVENT_UNAVAILABLE'; END IF;
  SELECT * INTO saved FROM swl_private.pf102_hit_before WHERE game_id=g.id AND version=g.version;
  IF NOT FOUND THEN RAISE EXCEPTION 'HIT_UNDO_SNAPSHOT_UNAVAILABLE'; END IF;
  prior:=jsonb_populate_record(NULL::public.swl_live_games,saved.prior);
  IF prior.id IS DISTINCT FROM g.id OR prior.version IS DISTINCT FROM g.version-1
    OR prior.status IS DISTINCT FROM 'IN_PROGRESS' OR prior.inning IS DISTINCT FROM g.inning
    OR prior.is_top IS DISTINCT FROM g.is_top OR prior.outs IS DISTINCT FROM g.outs
    OR g.home_hits IS DISTINCT FROM (prior.home_hits+ (CASE WHEN g.is_top THEN 0 ELSE 1 END))
    OR g.away_hits IS DISTINCT FROM (prior.away_hits+ (CASE WHEN g.is_top THEN 1 ELSE 0 END))
    OR g.home_errors IS DISTINCT FROM prior.home_errors OR g.away_errors IS DISTINCT FROM prior.away_errors
    OR prior.swl_finish_requested_by IS NOT NULL OR prior.swl_cancel_requested_by IS NOT NULL
    OR prior.swl_knockout_pending IS NOT NULL
  THEN RAISE EXCEPTION 'HIT_UNDO_SNAPSHOT_INVALID'; END IF;
  SELECT next_order INTO cursor_now FROM public.swl_game_batting_turns
     WHERE game_id=g.id AND team_id=team FOR UPDATE;
  SELECT CASE WHEN coalesce(saved.cursor_before,1)=jsonb_array_length(l.lineup) THEN 1 ELSE coalesce(saved.cursor_before,1)+1 END
    INTO cursor_expected FROM public.swl_game_lineups l WHERE l.game_id=g.id AND l.team_id=team;
  IF cursor_expected IS NULL OR cursor_now IS DISTINCT FROM cursor_expected
  THEN RAISE EXCEPTION 'HIT_UNDO_CURSOR_CHANGED'; END IF;
  SELECT * INTO pitch FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=g.version FOR UPDATE;
  IF NOT FOUND OR pitch.pitcher_id IS DISTINCT FROM saved.pitcher_id OR pitch.hits IS DISTINCT FROM 1
    OR pitch.outs IS DISTINCT FROM 0 OR pitch.walks IS DISTINCT FROM 0 OR pitch.strikes_out IS DISTINCT FROM 0
  THEN RAISE EXCEPTION 'HIT_UNDO_PITCHING_MISMATCH'; END IF;
  UPDATE public.swl_live_games SET
    balls=prior.balls,strikes=prior.strikes,bases_state=prior.bases_state,
    swl_base_players=prior.swl_base_players,swl_ghost_player=prior.swl_ghost_player,
    home_runs=prior.home_runs,away_runs=prior.away_runs,
    home_hits=prior.home_hits,away_hits=prior.away_hits,
    home_innings=prior.home_innings,away_innings=prior.away_innings,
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
  DELETE FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=g.version;
  -- Existing batting, fielding, history and spectator readers already consume UNDO_OUT/reverts_version.
  -- Keep the original HIT event and record the reversal as a new version.
  INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
  VALUES(g.id,actor,team,g.inning,g.is_top,'UNDO_OUT',
    jsonb_build_object('reverts_version',g.version,'previous_version',g.version,
      'reverts_type','HIT','pitching_credit',to_jsonb(pitch)),g.version+1);
  RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_OUT','reverts_type','HIT');
END;
$undo$;
REVOKE ALL ON FUNCTION public.swl_v59_undo_last_hit(uuid,bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_undo_last_hit(uuid,bigint) TO authenticated;
COMMIT;
