-- PF106-D: private, explicit SF -> AB reclassification. Candidate only.
-- Execute only with separate authorization in an isolated database.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $deps$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_apply_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'f1ce8389404c6c0b0e771179866342e3'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_undo_fourth_out(uuid,bigint)'::regprocedure) IS DISTINCT FROM 'd394df2d3292423aa2154b2e68c6c613'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_plan_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'e63242507182180d3bc605024c6cf8ff'
 THEN RAISE EXCEPTION 'PF106D_DEPENDENCY_DRIFT'; END IF;
END $deps$;

CREATE FUNCTION swl_private.pf106d_apply_sf_to_ab(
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
 IF g.swl_cl_capture_enabled IS DISTINCT FROM false THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
 SELECT * INTO STRICT e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF e.event_type IS DISTINCT FROM 'COMPOUND_OUT' THEN RAISE EXCEPTION 'PF106B_ORIGINAL_REQUIRED'; END IF;
 IF actor IS DISTINCT FROM e.actor_id
 OR actor IS DISTINCT FROM (CASE WHEN e.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
 OR public.swl_can_manage_roster(e.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_NOT_ORIGINAL_SCORER' USING ERRCODE='42501'; END IF;
 plan:=swl_private.pf106_plan_fourth_out(g.id,g.version,p_source,p_base,p_kind,false,p_window_confirmed);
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
 SELECT * INTO STRICT b FROM swl_private.pf103_before WHERE game_id=g.id AND version=e.version;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,b.prior);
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
   'score_overlay',revised,'removed_scorer_ids',plan->'removed_scorer_ids'),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','BASE_APPEAL','appeal_original_version',e.version,'score',after_score);
END;
$body$;

REVOKE ALL ON FUNCTION swl_private.pf106d_apply_sf_to_ab(uuid,bigint,integer,integer,text,boolean,boolean,boolean) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
