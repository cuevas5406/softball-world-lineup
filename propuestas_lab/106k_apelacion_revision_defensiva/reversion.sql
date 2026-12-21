BEGIN;
SET LOCAL lock_timeout='5s';
LOCK TABLE public.swl_game_events IN ACCESS EXCLUSIVE MODE;
DO $guard$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_undo_fourth_out(uuid,bigint)'::regprocedure) IS DISTINCT FROM 'f8cca1e4821433c12724c600d667d538' THEN RAISE EXCEPTION 'PF106K_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106h_undo_force_hit_to_fc(uuid,bigint)'::regprocedure) IS DISTINCT FROM '0a1ae131c889fc15cc2cebe198caeb1a' THEN RAISE EXCEPTION 'PF106K_DEPENDENCY_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM public.swl_game_events WHERE event_type='BASE_APPEAL' AND event_data ? 'appeal_defense_review')
 THEN RAISE EXCEPTION 'PF106K_HISTORICAL_REVERSION_BLOCKED'; END IF;
END $guard$;
DROP FUNCTION public.swl_v59_apply_reviewed_defense_appeal(uuid,bigint,text,integer,integer,text,boolean,boolean,boolean,boolean,jsonb);
CREATE OR REPLACE FUNCTION swl_private.pf106_undo_fourth_out(p_game_id uuid,p_expected_version bigint)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE g public.swl_live_games%ROWTYPE; m public.swl_game_events%ROWTYPE; actor uuid:=auth.uid(); saved jsonb; actual_score jsonb;
BEGIN
 SELECT * INTO STRICT g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF g.version IS DISTINCT FROM p_expected_version OR g.status IS DISTINCT FROM 'IN_PROGRESS'
 OR coalesce(g.swl_home_signed,false) OR coalesce(g.swl_away_signed,false)
 OR g.swl_cancel_requested_by IS NOT NULL OR g.swl_finish_requested_by IS NOT NULL OR g.swl_knockout_pending IS NOT NULL
 THEN RAISE EXCEPTION 'PF106B_UNDO_STALE'; END IF;
 SELECT * INTO STRICT m FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF m.event_type IS DISTINCT FROM 'BASE_APPEAL' THEN RAISE EXCEPTION 'PF106B_UNDO_NOT_APPEAL'; END IF;
 IF actor IS NULL OR actor IS DISTINCT FROM m.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN m.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(m.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_UNDO_NOT_ALLOWED' USING ERRCODE='42501'; END IF;
 saved:=m.event_data->'score_before';
 actual_score:=jsonb_build_object('home_runs',g.home_runs,'away_runs',g.away_runs,'home_innings',g.home_innings,'away_innings',g.away_innings);
 IF jsonb_typeof(saved) IS DISTINCT FROM 'object' OR actual_score IS DISTINCT FROM m.event_data->'score_after'
 THEN RAISE EXCEPTION 'PF106B_UNDO_SCORE_DRIFT'; END IF;
 UPDATE public.swl_live_games SET home_runs=(saved->>'home_runs')::int,away_runs=(saved->>'away_runs')::int,
 home_innings=saved->'home_innings',away_innings=saved->'away_innings',version=g.version+1,updated_at=now() WHERE id=g.id;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,actor,m.batting_team_id,m.inning,m.is_top,'UNDO_APPEAL',jsonb_build_object(
 'appeal_original_version',m.event_data->'appeal_original_version','appeal_applied_version',m.version,
 'appeal_removed_runs',m.event_data->'appeal_removed_runs','appeal_kind',m.event_data->'appeal_kind'),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_APPEAL','score',saved);
END;
$body$;

CREATE OR REPLACE FUNCTION swl_private.pf106h_undo_force_hit_to_fc(p_game_id uuid,p_expected_version bigint)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE g public.swl_live_games%ROWTYPE; m public.swl_game_events%ROWTYPE; actor uuid:=auth.uid(); saved jsonb; actual_score jsonb; original_version bigint;
 p public.swl_v56_pitching_events%ROWTYPE; restored public.swl_v56_pitching_events%ROWTYPE;
BEGIN
 SELECT * INTO STRICT g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF g.version IS DISTINCT FROM p_expected_version OR g.status IS DISTINCT FROM 'IN_PROGRESS'
 OR coalesce(g.swl_home_signed,false) OR coalesce(g.swl_away_signed,false)
 OR g.swl_cancel_requested_by IS NOT NULL OR g.swl_finish_requested_by IS NOT NULL OR g.swl_knockout_pending IS NOT NULL
 THEN RAISE EXCEPTION 'PF106B_UNDO_STALE'; END IF;
 SELECT * INTO STRICT m FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF m.event_type IS DISTINCT FROM 'BASE_APPEAL' OR m.event_data->>'appeal_classification' IS DISTINCT FROM 'HIT_TO_FC' THEN RAISE EXCEPTION 'PF106B_UNDO_NOT_APPEAL'; END IF;
 IF actor IS NULL OR actor IS DISTINCT FROM m.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN m.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(m.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_UNDO_NOT_ALLOWED' USING ERRCODE='42501'; END IF;
 saved:=m.event_data->'score_before';
 actual_score:=jsonb_build_object('home_runs',g.home_runs,'away_runs',g.away_runs,'home_innings',g.home_innings,'away_innings',g.away_innings,'home_hits',g.home_hits,'away_hits',g.away_hits);
 IF jsonb_typeof(saved) IS DISTINCT FROM 'object' OR actual_score IS DISTINCT FROM m.event_data->'score_after'
 THEN RAISE EXCEPTION 'PF106B_UNDO_SCORE_DRIFT'; END IF;
 original_version:=(m.event_data->>'appeal_original_version')::bigint;
 IF original_version IS DISTINCT FROM m.version-1 THEN RAISE EXCEPTION 'PF106H_UNDO_ORIGINAL'; END IF;
 SELECT * INTO STRICT p FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=original_version FOR UPDATE;
 IF to_jsonb(p) IS DISTINCT FROM m.event_data->'pitch_after' OR p.hits IS DISTINCT FROM 0 OR
  m.event_data->'pitch_before'->'hits' IS DISTINCT FROM '1'::jsonb
 THEN RAISE EXCEPTION 'PF106H_UNDO_PITCH_DRIFT'; END IF;
 UPDATE public.swl_v56_pitching_events SET hits=1 WHERE game_id=g.id AND version=original_version RETURNING * INTO STRICT restored;
 IF to_jsonb(restored) IS DISTINCT FROM m.event_data->'pitch_before' THEN RAISE EXCEPTION 'PF106H_UNDO_PITCH_SIDE_EFFECT'; END IF;
 UPDATE public.swl_live_games SET home_runs=(saved->>'home_runs')::int,away_runs=(saved->>'away_runs')::int,
 home_innings=saved->'home_innings',away_innings=saved->'away_innings',home_hits=(saved->>'home_hits')::int,away_hits=(saved->>'away_hits')::int,version=g.version+1,updated_at=now() WHERE id=g.id;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,actor,m.batting_team_id,m.inning,m.is_top,'UNDO_APPEAL',jsonb_build_object(
 'appeal_original_version',m.event_data->'appeal_original_version','appeal_applied_version',m.version,
 'appeal_removed_runs',m.event_data->'appeal_removed_runs','appeal_kind',m.event_data->'appeal_kind','appeal_classification','HIT_TO_FC'),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_APPEAL','score',saved);
END;
$body$;
DROP FUNCTION swl_private.pf106k_restore_defense(uuid,public.swl_game_events);
DO $verify$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_undo_fourth_out(uuid,bigint)'::regprocedure) IS DISTINCT FROM 'd394df2d3292423aa2154b2e68c6c613' THEN RAISE EXCEPTION 'PF106K_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106h_undo_force_hit_to_fc(uuid,bigint)'::regprocedure) IS DISTINCT FROM '76ec194eb37cf7eb0ded697f10bb1aff' THEN RAISE EXCEPTION 'PF106K_DEPENDENCY_DRIFT'; END IF;
END $verify$;
COMMIT;
