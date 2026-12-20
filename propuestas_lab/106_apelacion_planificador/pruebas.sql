-- Run ONLY in authorized isolated PostgreSQL after dependencies and PF106-A.
BEGIN;
DO $test$
DECLARE
 prior jsonb:='{"outs":1,"swl_base_players":["00000000-0000-0000-0000-000000000001","00000000-0000-0000-0000-000000000002","00000000-0000-0000-0000-000000000003"]}';
 e jsonb:='{"batter_id":"00000000-0000-0000-0000-000000000004","outs_added":2,"runs":2,"rbi":2,"compound_undo_available":true,"plate_appearance_completed":true,"retirements":[{"source":0,"kind":"CATCH","at_base":0},{"source":1,"kind":"TAG","at_base":2}],"safe_destinations":{"2":4,"3":4},"runs_before_final_out":[2,3],"scoring_player_ids":["00000000-0000-0000-0000-000000000002","00000000-0000-0000-0000-000000000003"]}';
 d jsonb;
BEGIN
 d:=swl_private.pf106_fourth_out_delta(e,prior,2,2,'EARLY_RETOUCH',false,true);
 IF d->'runs_delta' IS DISTINCT FROM '-1'::jsonb OR d->'rbi_delta' IS DISTINCT FROM '-1'::jsonb
   OR d->'removed_sources' IS DISTINCT FROM '[2]'::jsonb OR d->'retained_scorer_ids' IS DISTINCT FROM '["00000000-0000-0000-0000-000000000003"]'::jsonb
   OR d->'outs_delta' IS DISTINCT FROM '0'::jsonb OR d->'pitching_outs_delta' IS DISTINCT FROM '0'::jsonb
   OR d->'pa_delta' IS DISTINCT FROM '0'::jsonb OR d->'apply_allowed' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'TEST_RETOUCH_ONE %',d; END IF;
 d:=swl_private.pf106_fourth_out_delta(e,prior,3,3,'EARLY_RETOUCH',false,true);
 IF d->'runs_delta' IS DISTINCT FROM '-2'::jsonb OR d->'rbi_delta' IS DISTINCT FROM '-2'::jsonb THEN RAISE EXCEPTION 'TEST_PRECEDING %',d; END IF;
 d:=swl_private.pf106_fourth_out_delta(e||'{"rbi":1}',prior,2,2,'EARLY_RETOUCH',false,true);
 IF d->'rbi_delta' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'TEST_RBI_AMBIGUOUS'; END IF;
 d:=swl_private.pf106_fourth_out_delta(e||'{"rbi":1,"rbi_sources":[3]}',prior,2,2,'EARLY_RETOUCH',false,true);
 IF d->'rbi_delta' IS DISTINCT FROM '0'::jsonb THEN RAISE EXCEPTION 'TEST_RBI_IDENTITY'; END IF;
 BEGIN
   PERFORM swl_private.pf106_fourth_out_delta(e,prior,2,2,'EARLY_RETOUCH',false,false);
   RAISE EXCEPTION 'TEST_WINDOW_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PF106_INPUT_OR_WINDOW' THEN RAISE; END IF; END;
 BEGIN
   PERFORM swl_private.pf106_fourth_out_delta(e,prior,1,2,'MISSED_BASE',false,true);
   RAISE EXCEPTION 'TEST_RETIRED_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PF106_INELIGIBLE_RUNNER' THEN RAISE; END IF; END;
 BEGIN
   PERFORM swl_private.pf106_fourth_out_delta(e,prior,2,3,'MISSED_BASE',true,true);
   RAISE EXCEPTION 'TEST_FORCE_AFTER_CATCH_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PF106_INVALID_RULING' THEN RAISE; END IF; END;
 BEGIN
   PERFORM swl_private.pf106_fourth_out_delta(e||'{"scoring_player_ids":["00000000-0000-0000-0000-000000000001","00000000-0000-0000-0000-000000000003"]}',prior,2,2,'EARLY_RETOUCH',false,true);
   RAISE EXCEPTION 'TEST_WRONG_ID_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PF106_RUN_IDENTITY_MISMATCH' THEN RAISE; END IF; END;
 IF has_function_privilege('anon','swl_private.pf106_plan_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)','EXECUTE')
    OR has_function_privilege('authenticated','swl_private.pf106_plan_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)','EXECUTE')
    OR has_function_privilege('service_role','swl_private.pf106_plan_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)','EXECUTE')
    OR has_function_privilege('anon','swl_private.pf106_fourth_out_delta(jsonb,jsonb,integer,integer,text,boolean,boolean)','EXECUTE')
    OR has_function_privilege('authenticated','swl_private.pf106_fourth_out_delta(jsonb,jsonb,integer,integer,text,boolean,boolean)','EXECUTE')
    OR has_function_privilege('service_role','swl_private.pf106_fourth_out_delta(jsonb,jsonb,integer,integer,text,boolean,boolean)','EXECUTE')
 THEN RAISE EXCEPTION 'TEST_ACL'; END IF;
END
$test$;
ROLLBACK;
