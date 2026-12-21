-- PF106-J candidate: CL active ONLY when entire corrected half has zero runs.
-- Install after approved B/D/F/H and their C/E/G/I facades. Do not execute without approval.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $deps$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_apply_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'f1ce8389404c6c0b0e771179866342e3' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106d_apply_sf_to_ab(uuid,bigint,integer,integer,text,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'ebbabfd4ea2ec0f0a0548e816cfbb9b7' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106f_apply_force_fc(uuid,bigint,integer,integer,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM '68592592210aba3531cf58b50796d689' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106h_apply_force_hit_to_fc(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'a9af676316904287c718241460880a90' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
END $deps$;
CREATE FUNCTION swl_private.pf106j_assert_zero_half(p_prior public.swl_live_games,p_revised_runs integer)
RETURNS void LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $body$
DECLARE innings jsonb; total integer; x jsonb; sum_runs bigint:=0;
BEGIN
 IF p_prior.swl_cl_capture_enabled IS DISTINCT FROM true
 OR p_revised_runs IS DISTINCT FROM 0
 OR p_prior.is_top IS NULL OR p_prior.inning IS NULL OR p_prior.inning NOT BETWEEN 1 AND 100
 THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
 innings:=coalesce(CASE WHEN p_prior.is_top THEN p_prior.away_innings ELSE p_prior.home_innings END,'[]'::jsonb);
 total:=CASE WHEN p_prior.is_top THEN p_prior.away_runs ELSE p_prior.home_runs END;
 IF jsonb_typeof(innings) IS DISTINCT FROM 'array' OR total IS NULL OR total<0
 THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
 IF jsonb_array_length(innings)>p_prior.inning THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(innings) LOOP
   IF jsonb_typeof(x) IS DISTINCT FROM 'number' OR x::text !~ '^[0-9]+$' THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
   sum_runs:=sum_runs+(x::text)::bigint;
 END LOOP;
 IF sum_runs IS DISTINCT FROM total::bigint OR coalesce((innings->>(p_prior.inning-1))::bigint,0)<>0
 THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
END;
$body$;
REVOKE ALL ON FUNCTION swl_private.pf106j_assert_zero_half(public.swl_live_games,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION swl_private.pf106_apply_fourth_out(
 p_game_id uuid,p_expected_version bigint,p_source integer,p_base integer,
 p_kind text,p_window_confirmed boolean,p_review_unchanged boolean)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE
 g public.swl_live_games%ROWTYPE; e public.swl_game_events%ROWTYPE; b swl_private.pf103_before%ROWTYPE;
 prior public.swl_live_games%ROWTYPE; actor uuid:=auth.uid(); plan jsonb; revised jsonb;
 before_score jsonb; after_score jsonb; actual_score jsonb; runs integer; rbi integer; removed jsonb; name text; filtered jsonb;
BEGIN
 IF actor IS NULL OR p_review_unchanged IS DISTINCT FROM true THEN RAISE EXCEPTION 'PF106B_REVIEW_REQUIRED' USING ERRCODE='42501'; END IF;
 SELECT * INTO STRICT g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'PF106B_STALE'; END IF;
 IF g.swl_cl_capture_enabled IS NULL THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
 SELECT * INTO STRICT e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF e.event_type IS DISTINCT FROM 'COMPOUND_OUT' THEN RAISE EXCEPTION 'PF106B_ORIGINAL_REQUIRED'; END IF;
 IF actor IS DISTINCT FROM e.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN e.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(e.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_NOT_ORIGINAL_SCORER' USING ERRCODE='42501'; END IF;
 plan:=swl_private.pf106_plan_fourth_out(g.id,g.version,p_source,p_base,p_kind,false,p_window_confirmed);
 SELECT * INTO STRICT b FROM swl_private.pf103_before WHERE game_id=g.id AND version=e.version;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,b.prior);
 IF g.swl_cl_capture_enabled THEN
   PERFORM swl_private.pf106j_assert_zero_half(prior,(e.event_data->>'runs')::int+(plan->>'runs_delta')::int);
 END IF;
 IF jsonb_typeof(plan->'rbi_delta') IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'PF106B_RBI_REVIEW_REQUIRED'; END IF;
 runs:=(e.event_data->>'runs')::int+(plan->>'runs_delta')::int;
 rbi:=(e.event_data->>'rbi')::int+(plan->>'rbi_delta')::int;
 IF runs<0 OR rbi<0 OR rbi>runs OR (e.event_data->>'sf'='1' AND (runs=0 OR rbi=0))
 THEN RAISE EXCEPTION 'PF106B_CLASSIFICATION_REVIEW_REQUIRED'; END IF;

 before_score:=swl_private.pf106_score_from_prior(prior,(e.event_data->>'runs')::int);
 after_score:=swl_private.pf106_score_from_prior(prior,runs);
 actual_score:=jsonb_build_object('home_runs',g.home_runs,'away_runs',g.away_runs,'home_innings',g.home_innings,'away_innings',g.away_innings);
 IF actual_score IS DISTINCT FROM before_score THEN RAISE EXCEPTION 'PF106B_INNING_SCORE_DRIFT'; END IF;
 removed:=plan->'removed_sources';
 revised:=jsonb_build_object('runs',runs,'rbi',rbi,'scoring_player_ids',plan->'retained_scorer_ids');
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
   version=g.version+1,updated_at=now() WHERE id=g.id;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,actor,e.batting_team_id,e.inning,e.is_top,'BASE_APPEAL',jsonb_build_object(
   'appeal_original_version',e.version,'appeal_removed_runs',-(plan->>'runs_delta')::int,
   'appeal_kind',p_kind,'appealed_player_id',plan->'appealed_player_id','appealed_base',p_base,
   'appeal_review_unchanged',true,'score_before',before_score,'score_after',after_score,
   'score_overlay',revised,'removed_scorer_ids',plan->'removed_scorer_ids') || CASE WHEN g.swl_cl_capture_enabled THEN jsonb_build_object('appeal_cl_scope','ZERO_HALF') ELSE '{}'::jsonb END,g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','BASE_APPEAL','appeal_original_version',e.version,'score',after_score);
END;
$body$;

CREATE OR REPLACE FUNCTION swl_private.pf106d_apply_sf_to_ab(
 p_game_id uuid,p_expected_version bigint,p_source integer,p_base integer,
 p_kind text,p_window_confirmed boolean,p_review_sf_to_ab boolean,p_review_other_unchanged boolean)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE
 g public.swl_live_games%ROWTYPE; e public.swl_game_events%ROWTYPE; b swl_private.pf103_before%ROWTYPE;
 prior public.swl_live_games%ROWTYPE; actor uuid:=auth.uid(); plan jsonb; revised jsonb;
 before_score jsonb; after_score jsonb; actual_score jsonb; runs integer; rbi integer; removed jsonb; name text; filtered jsonb;
BEGIN
 IF actor IS NULL OR p_review_sf_to_ab IS DISTINCT FROM true OR p_review_other_unchanged IS DISTINCT FROM true THEN RAISE EXCEPTION 'PF106D_REVIEW_REQUIRED' USING ERRCODE='42501'; END IF;
 SELECT * INTO STRICT g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'PF106B_STALE'; END IF;
 IF g.swl_cl_capture_enabled IS NULL THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
 SELECT * INTO STRICT e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF e.event_type IS DISTINCT FROM 'COMPOUND_OUT' THEN RAISE EXCEPTION 'PF106B_ORIGINAL_REQUIRED'; END IF;
 IF actor IS DISTINCT FROM e.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN e.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(e.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_NOT_ORIGINAL_SCORER' USING ERRCODE='42501'; END IF;
 plan:=swl_private.pf106_plan_fourth_out(g.id,g.version,p_source,p_base,p_kind,false,p_window_confirmed);
 SELECT * INTO STRICT b FROM swl_private.pf103_before WHERE game_id=g.id AND version=e.version;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,b.prior);
 IF g.swl_cl_capture_enabled THEN
   PERFORM swl_private.pf106j_assert_zero_half(prior,(e.event_data->>'runs')::int+(plan->>'runs_delta')::int);
 END IF;
 IF jsonb_typeof(plan->'rbi_delta') IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'PF106B_RBI_REVIEW_REQUIRED'; END IF;
 runs:=(e.event_data->>'runs')::int+(plan->>'runs_delta')::int;
 rbi:=(e.event_data->>'rbi')::int+(plan->>'rbi_delta')::int;
 -- Only a recorded, caught sacrifice fly whose entire scoring is void.
 -- A surviving run, uncertain RBI, uncaught ball or changed defense requires
 -- a different official classification, never an automatic guess.
 IF e.event_data->'sf' IS DISTINCT FROM '1'::jsonb
 OR e.event_data->'ab' IS DISTINCT FROM '0'::jsonb
 OR e.event_data->'retirements'->0->>'kind' IS DISTINCT FROM 'CATCH'
 OR e.event_data->'retirements'->0->>'source' IS DISTINCT FROM '0'
 OR runs IS DISTINCT FROM 0 OR rbi IS DISTINCT FROM 0
 THEN RAISE EXCEPTION 'PF106D_NOT_FULL_SF_REVERSAL'; END IF;

 before_score:=swl_private.pf106_score_from_prior(prior,(e.event_data->>'runs')::int);
 after_score:=swl_private.pf106_score_from_prior(prior,runs);
 actual_score:=jsonb_build_object('home_runs',g.home_runs,'away_runs',g.away_runs,'home_innings',g.home_innings,'away_innings',g.away_innings);
 IF actual_score IS DISTINCT FROM before_score THEN RAISE EXCEPTION 'PF106B_INNING_SCORE_DRIFT'; END IF;
 removed:=plan->'removed_sources';
 revised:=jsonb_build_object('runs',runs,'rbi',rbi,'scoring_player_ids',plan->'retained_scorer_ids','ab',1,'sf',0);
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
   version=g.version+1,updated_at=now() WHERE id=g.id;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,actor,e.batting_team_id,e.inning,e.is_top,'BASE_APPEAL',jsonb_build_object(
   'appeal_original_version',e.version,'appeal_removed_runs',-(plan->>'runs_delta')::int,
   'appeal_kind',p_kind,'appealed_player_id',plan->'appealed_player_id','appealed_base',p_base,
   'appeal_review_other_unchanged',true,'appeal_classification','SF_TO_AB','score_before',before_score,'score_after',after_score,
   'score_overlay',revised,'removed_scorer_ids',plan->'removed_scorer_ids') || CASE WHEN g.swl_cl_capture_enabled THEN jsonb_build_object('appeal_cl_scope','ZERO_HALF') ELSE '{}'::jsonb END,g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','BASE_APPEAL','appeal_original_version',e.version,'score',after_score);
END;
$body$;

CREATE OR REPLACE FUNCTION swl_private.pf106f_apply_force_fc(
 p_game_id uuid,p_expected_version bigint,p_source integer,p_base integer,
 p_base_force_confirmed boolean,p_window_confirmed boolean,p_review_other_unchanged boolean)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE
 g public.swl_live_games%ROWTYPE; e public.swl_game_events%ROWTYPE; b swl_private.pf103_before%ROWTYPE;
 prior public.swl_live_games%ROWTYPE; actor uuid:=auth.uid(); plan jsonb; revised jsonb;
 before_score jsonb; after_score jsonb; actual_score jsonb; runs integer; rbi integer; removed jsonb; name text; filtered jsonb;
BEGIN
 IF actor IS NULL OR p_base_force_confirmed IS DISTINCT FROM true OR p_review_other_unchanged IS DISTINCT FROM true THEN RAISE EXCEPTION 'PF106F_REVIEW_REQUIRED' USING ERRCODE='42501'; END IF;
 SELECT * INTO STRICT g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF g.version IS DISTINCT FROM p_expected_version THEN RAISE EXCEPTION 'PF106B_STALE'; END IF;
 IF g.swl_cl_capture_enabled IS NULL THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
 SELECT * INTO STRICT e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF e.event_type IS DISTINCT FROM 'COMPOUND_OUT' THEN RAISE EXCEPTION 'PF106B_ORIGINAL_REQUIRED'; END IF;
 IF actor IS DISTINCT FROM e.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN e.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(e.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_NOT_ORIGINAL_SCORER' USING ERRCODE='42501'; END IF;
 plan:=swl_private.pf106_plan_fourth_out(g.id,g.version,p_source,p_base,'MISSED_BASE',true,p_window_confirmed);
 SELECT * INTO STRICT b FROM swl_private.pf103_before WHERE game_id=g.id AND version=e.version;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,b.prior);
 IF g.swl_cl_capture_enabled THEN
   PERFORM swl_private.pf106j_assert_zero_half(prior,(e.event_data->>'runs')::int+(plan->>'runs_delta')::int);
 END IF;
 IF jsonb_typeof(plan->'rbi_delta') IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'PF106B_RBI_REVIEW_REQUIRED'; END IF;
 runs:=(e.event_data->>'runs')::int+(plan->>'runs_delta')::int;
 rbi:=(e.event_data->>'rbi')::int+(plan->>'rbi_delta')::int;
 -- Only an original no-hit fielder's choice; the appeal is explicitly a
 -- missed forced base. Never keep a hit or error classification by assumption.
 IF e.event_data->>'play_kind' IS DISTINCT FROM 'FIELDER_CHOICE'
 OR e.event_data->'ab' IS DISTINCT FROM '1'::jsonb
 OR e.event_data->'sf' IS DISTINCT FROM '0'::jsonb
 OR coalesce(e.event_data->>'batter_base','0')<>'0'
 OR coalesce(e.event_data->>'errors_added','0')<>'0'
 OR runs IS DISTINCT FROM 0 OR rbi IS DISTINCT FROM 0
 THEN RAISE EXCEPTION 'PF106F_NOT_NO_HIT_FC'; END IF;

 before_score:=swl_private.pf106_score_from_prior(prior,(e.event_data->>'runs')::int);
 after_score:=swl_private.pf106_score_from_prior(prior,runs);
 actual_score:=jsonb_build_object('home_runs',g.home_runs,'away_runs',g.away_runs,'home_innings',g.home_innings,'away_innings',g.away_innings);
 IF actual_score IS DISTINCT FROM before_score THEN RAISE EXCEPTION 'PF106B_INNING_SCORE_DRIFT'; END IF;
 removed:=plan->'removed_sources';
 revised:=jsonb_build_object('runs',runs,'rbi',rbi,'scoring_player_ids',plan->'retained_scorer_ids');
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
   version=g.version+1,updated_at=now() WHERE id=g.id;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,actor,e.batting_team_id,e.inning,e.is_top,'BASE_APPEAL',jsonb_build_object(
   'appeal_original_version',e.version,'appeal_removed_runs',-(plan->>'runs_delta')::int,
   'appeal_kind','MISSED_BASE','appealed_player_id',plan->'appealed_player_id','appealed_base',p_base,
   'appeal_review_other_unchanged',true,'appeal_force_confirmed',true,'appeal_force_scope','FC_UNCHANGED','score_before',before_score,'score_after',after_score,
   'score_overlay',revised,'removed_scorer_ids',plan->'removed_scorer_ids') || CASE WHEN g.swl_cl_capture_enabled THEN jsonb_build_object('appeal_cl_scope','ZERO_HALF') ELSE '{}'::jsonb END,g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','BASE_APPEAL','appeal_original_version',e.version,'score',after_score);
END;
$body$;

CREATE OR REPLACE FUNCTION swl_private.pf106h_apply_force_hit_to_fc(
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
 IF g.swl_cl_capture_enabled IS NULL THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
 SELECT * INTO STRICT e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF e.event_type IS DISTINCT FROM 'COMPOUND_OUT' THEN RAISE EXCEPTION 'PF106B_ORIGINAL_REQUIRED'; END IF;
 IF actor IS DISTINCT FROM e.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN e.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(e.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_NOT_ORIGINAL_SCORER' USING ERRCODE='42501'; END IF;
 plan:=swl_private.pf106_plan_fourth_out(g.id,g.version,p_source,p_base,'MISSED_BASE',true,p_window_confirmed);
 SELECT * INTO STRICT b FROM swl_private.pf103_before WHERE game_id=g.id AND version=e.version;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,b.prior);
 IF g.swl_cl_capture_enabled THEN
   PERFORM swl_private.pf106j_assert_zero_half(prior,(e.event_data->>'runs')::int+(plan->>'runs_delta')::int);
 END IF;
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
   'score_overlay',revised,'removed_scorer_ids',plan->'removed_scorer_ids') || CASE WHEN g.swl_cl_capture_enabled THEN jsonb_build_object('appeal_cl_scope','ZERO_HALF') ELSE '{}'::jsonb END,g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','BASE_APPEAL','appeal_original_version',e.version,'score',after_score);
END;
$body$;
DO $verify$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_apply_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)'::regprocedure) IS DISTINCT FROM '3a9919236d8215cb002b046994897ab9' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106d_apply_sf_to_ab(uuid,bigint,integer,integer,text,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'a4c1e13e6927b5273a4ee220863c667e' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106f_apply_force_fc(uuid,bigint,integer,integer,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM '0ac0d9221bcbe37100df233603693534' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106h_apply_force_hit_to_fc(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean)'::regprocedure) IS DISTINCT FROM '31a5e990ca1d096ee2c20884c5b7c66a' THEN RAISE EXCEPTION 'PF106J_DEPENDENCY_DRIFT'; END IF;
END $verify$;
COMMIT;
