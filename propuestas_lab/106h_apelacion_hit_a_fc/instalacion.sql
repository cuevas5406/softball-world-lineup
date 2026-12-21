-- PF106-H private: force appeal with hit -> FC. Candidate only.
-- Distinct score audit includes hit fields, so generic PF106-B undo fails closed.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $deps$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106f_apply_force_fc(uuid,bigint,integer,integer,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM '68592592210aba3531cf58b50796d689'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_undo_fourth_out(uuid,bigint)'::regprocedure) IS DISTINCT FROM 'd394df2d3292423aa2154b2e68c6c613'
 THEN RAISE EXCEPTION 'PF106H_DEPENDENCY_DRIFT'; END IF;
END $deps$;
CREATE FUNCTION swl_private.pf106h_apply_force_hit_to_fc(
 p_game_id uuid,p_expected_version bigint,p_source integer,p_base integer,
 p_base_force_confirmed boolean,p_window_confirmed boolean,p_review_hit_to_fc boolean,p_review_other_unchanged boolean)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE
 g public.swl_live_games%ROWTYPE; e public.swl_game_events%ROWTYPE; b swl_private.pf103_before%ROWTYPE;
 prior public.swl_live_games%ROWTYPE; actor uuid:=auth.uid(); plan jsonb; revised jsonb;
 p_before public.swl_v56_pitching_events%ROWTYPE; p_after public.swl_v56_pitching_events%ROWTYPE;
 before_score jsonb; after_score jsonb; actual_score jsonb; runs integer; rbi integer; removed jsonb; name text; filtered jsonb;
BEGIN
 IF actor IS NULL OR p_base_force_confirmed IS DISTINCT FROM true OR p_review_hit_to_fc IS DISTINCT FROM true OR p_review_other_unchanged IS DISTINCT FROM true THEN RAISE EXCEPTION 'PF106H_REVIEW_REQUIRED' USING ERRCODE='42501'; END IF;
 SELECT * INTO STRICT g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'PF106B_STALE'; END IF;
 IF g.swl_cl_capture_enabled IS DISTINCT FROM false THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
 SELECT * INTO STRICT e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF e.event_type IS DISTINCT FROM 'COMPOUND_OUT' THEN RAISE EXCEPTION 'PF106B_ORIGINAL_REQUIRED'; END IF;
 IF actor IS DISTINCT FROM e.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN e.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(e.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_NOT_ORIGINAL_SCORER' USING ERRCODE='42501'; END IF;
 plan:=swl_private.pf106_plan_fourth_out(g.id,g.version,p_source,p_base,'MISSED_BASE',true,p_window_confirmed);
 IF jsonb_typeof(plan->'rbi_delta') IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'PF106B_RBI_REVIEW_REQUIRED'; END IF;
 runs:=(e.event_data->>'runs')::int+(plan->>'runs_delta')::int;
 rbi:=(e.event_data->>'rbi')::int+(plan->>'rbi_delta')::int;
 -- Only a single clean hit classification with an actual tagged out,
 -- no fielding-error or other scoring reclassification.
 IF e.event_data->>'play_kind' IS DISTINCT FROM 'MIXED_BATTED'
 OR e.event_data->'ab' IS DISTINCT FROM '1'::jsonb
 OR e.event_data->'sf' IS DISTINCT FROM '0'::jsonb
 OR coalesce(e.event_data->>'batter_base','') NOT IN ('1','2','3')
 OR e.event_data->'errors_added' IS DISTINCT FROM '0'::jsonb
 OR e.event_data->'outs_added' IS DISTINCT FROM '1'::jsonb
 OR e.event_data->'retirements'->0->>'kind' IS DISTINCT FROM 'TAG'
 OR runs IS DISTINCT FROM 0 OR rbi IS DISTINCT FROM 0
 THEN RAISE EXCEPTION 'PF106H_NOT_CLEAN_HIT'; END IF;
 SELECT * INTO STRICT b FROM swl_private.pf103_before WHERE game_id=g.id AND version=e.version;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,b.prior);
 before_score:=swl_private.pf106_score_from_prior(prior,(e.event_data->>'runs')::int)||jsonb_build_object('home_hits',prior.home_hits+CASE WHEN e.is_top THEN 0 ELSE 1 END,'away_hits',prior.away_hits+CASE WHEN e.is_top THEN 1 ELSE 0 END);
 after_score:=swl_private.pf106_score_from_prior(prior,runs)||jsonb_build_object('home_hits',prior.home_hits,'away_hits',prior.away_hits);
 actual_score:=jsonb_build_object('home_runs',g.home_runs,'away_runs',g.away_runs,'home_innings',g.home_innings,'away_innings',g.away_innings,'home_hits',g.home_hits,'away_hits',g.away_hits);
 IF actual_score IS DISTINCT FROM before_score THEN RAISE EXCEPTION 'PF106B_INNING_SCORE_DRIFT'; END IF;
 SELECT * INTO STRICT p_before FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=e.version FOR UPDATE;
 IF p_before.pitcher_id IS DISTINCT FROM b.pitcher_id OR p_before.hits IS DISTINCT FROM 1
 OR p_before.outs IS DISTINCT FROM 1 OR p_before.walks IS DISTINCT FROM 0 OR p_before.strikes_out IS DISTINCT FROM 0
 THEN RAISE EXCEPTION 'PF106H_PITCH_DRIFT'; END IF;
 UPDATE public.swl_v56_pitching_events SET hits=0 WHERE game_id=g.id AND version=e.version RETURNING * INTO STRICT p_after;
 IF (to_jsonb(p_before)-'hits') IS DISTINCT FROM (to_jsonb(p_after)-'hits') OR p_after.hits IS DISTINCT FROM 0
 THEN RAISE EXCEPTION 'PF106H_PITCH_SIDE_EFFECT'; END IF;
 removed:=plan->'removed_sources';
 revised:=jsonb_build_object('runs',runs,'rbi',rbi,'scoring_player_ids',plan->'retained_scorer_ids','play_kind','FIELDER_CHOICE','batter_base',0);
 FOREACH name IN ARRAY ARRAY['runs_before_final_out','rbi_sources','error_only_run_sources'] LOOP
   IF e.event_data ? name THEN
     SELECT coalesce(jsonb_agg(v ORDER BY ord),'[]'::jsonb) INTO filtered
     FROM jsonb_array_elements(e.event_data->name) WITH ORDINALITY x(v,ord)
     WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(removed) r(s) WHERE r.s=x.v);
     revised:=revised||jsonb_build_object(name,filtered);
   END IF;
 END LOOP;
 UPDATE public.swl_live_games SET home_runs=(after_score->>'home_runs')::int,
   away_runs=(after_score->>'away_runs')::int,home_innings=after_score->'home_innings',away_innings=after_score->'away_innings',
   home_hits=(after_score->>'home_hits')::int,away_hits=(after_score->>'away_hits')::int,
   version=g.version+1,updated_at=now() WHERE id=g.id;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,actor,e.batting_team_id,e.inning,e.is_top,'BASE_APPEAL',jsonb_build_object(
   'appeal_original_version',e.version,'appeal_removed_runs',-(plan->>'runs_delta')::int,
   'appeal_kind','MISSED_BASE','appealed_player_id',plan->'appealed_player_id','appealed_base',p_base,
   'appeal_review_other_unchanged',true,'appeal_force_confirmed',true,'appeal_classification','HIT_TO_FC','pitch_before',to_jsonb(p_before),'pitch_after',to_jsonb(p_after),'score_before',before_score,'score_after',after_score,
   'score_overlay',revised,'removed_scorer_ids',plan->'removed_scorer_ids'),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','BASE_APPEAL','appeal_original_version',e.version,'score',after_score);
END;
$body$;

CREATE FUNCTION swl_private.pf106h_undo_force_hit_to_fc(p_game_id uuid,p_expected_version bigint)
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

REVOKE ALL ON FUNCTION swl_private.pf106h_apply_force_hit_to_fc(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION swl_private.pf106h_undo_force_hit_to_fc(uuid,bigint) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
