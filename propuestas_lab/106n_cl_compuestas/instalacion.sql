-- PF106-N candidato. Requiere autorización específica para ejecutar.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $patch$
DECLARE
 target regprocedure := to_regprocedure('swl_private.pf106l_plan_retained_clean(uuid,bigint,integer,integer,text,boolean)');
 apply_target regprocedure := to_regprocedure('swl_private.pf106_apply_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)');
 metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '2934ff34c0c6398c988b59bf83d86809'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=apply_target) IS DISTINCT FROM '17952b06bfc73c51f9cca551be60a74e'
 THEN RAISE EXCEPTION 'PF106N_DEPENDENCY_DRIFT'; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 IF has_function_privilege('anon',target,'EXECUTE')
 OR has_function_privilege('authenticated',target,'EXECUTE')
 OR has_function_privilege('service_role',target,'EXECUTE')
 THEN RAISE EXCEPTION 'PF106N_PLANNER_ACL'; END IF;
 EXECUTE $definition$CREATE OR REPLACE FUNCTION swl_private.pf106l_plan_retained_clean(
 p_game_id uuid,p_expected_version bigint,p_source integer,p_base integer,
 p_kind text,p_window_confirmed boolean)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path='' AS $body$
DECLARE
 v_game public.swl_live_games%ROWTYPE; v_final public.swl_game_events%ROWTYPE;
 v_saved swl_private.pf103_before%ROWTYPE; v_prior public.swl_live_games%ROWTYPE;
 v_checkpoint public.swl_live_games%ROWTYPE; v_compound swl_private.pf103_before%ROWTYPE;
 v_ids uuid[]; v_retired integer[]; v_retired_ids uuid[]; v_previous integer;
 v_event public.swl_game_events%ROWTYPE; v_pitch public.swl_v56_pitching_events%ROWTYPE;
 v_plan jsonb; v_data jsonb; v_ledger jsonb:='{}'; v_owner uuid; v_batter uuid; v_runner uuid;
 v_bases uuid[]:=ARRAY[NULL,NULL,NULL]::uuid[]; v_next uuid[]; v_scored uuid[];
 v_seen uuid[]; v_source integer; v_dest integer; v_key text; v_value jsonb;
 v_outs integer:=0; v_prior_runs integer:=0; v_final_runs integer; v_retained integer;
 v_innings jsonb; v_sum bigint:=0; v_total integer; v_first_version bigint; v_count bigint;
 v_original_score jsonb; v_actual_score jsonb; v_actor uuid:=auth.uid();
BEGIN
 SELECT lg.* INTO STRICT v_game FROM public.swl_live_games lg WHERE lg.id=p_game_id;
 SELECT ev.* INTO STRICT v_final FROM public.swl_game_events ev
 WHERE ev.game_id=p_game_id AND ev.version=p_expected_version;
 IF v_actor IS NULL OR v_actor IS DISTINCT FROM v_final.actor_id
 OR v_actor IS DISTINCT FROM (CASE WHEN v_final.is_top THEN v_game.away_manager_id ELSE v_game.home_manager_id END)
 OR public.swl_can_manage_roster(v_final.batting_team_id) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF106B_NOT_ORIGINAL_SCORER' USING ERRCODE='42501'; END IF;
 v_plan:=swl_private.pf106_plan_fourth_out(p_game_id,p_expected_version,p_source,p_base,p_kind,false,p_window_confirmed);
 SELECT sb.* INTO STRICT v_saved FROM swl_private.pf103_before sb
 WHERE sb.game_id=p_game_id AND sb.version=p_expected_version;
 v_prior:=jsonb_populate_record(NULL::public.swl_live_games,v_saved.prior);
 v_owner:=v_saved.pitcher_id;
 IF v_game.swl_cl_capture_enabled IS DISTINCT FROM true OR v_prior.swl_cl_capture_enabled IS DISTINCT FROM true
 OR v_owner IS NULL OR p_expected_version NOT BETWEEN 1 AND 3000
 OR (CASE WHEN v_final.is_top THEN v_game.home_errors ELSE v_game.away_errors END) IS DISTINCT FROM 0
 OR (CASE WHEN v_final.is_top THEN v_prior.home_errors ELSE v_prior.away_errors END) IS DISTINCT FROM 0
 OR coalesce(v_final.event_data->>'play_kind','') NOT IN ('DOUBLE_PLAY','TRIPLE_PLAY','FIELDER_CHOICE')
 OR jsonb_typeof(v_plan->'rbi_delta') IS DISTINCT FROM 'number'
 THEN RAISE EXCEPTION 'PF106L_UNSUPPORTED_HALF'; END IF;
 v_original_score:=swl_private.pf106_score_from_prior(v_prior,(v_final.event_data->>'runs')::integer);
 v_actual_score:=jsonb_build_object('home_runs',v_game.home_runs,'away_runs',v_game.away_runs,
   'home_innings',v_game.home_innings,'away_innings',v_game.away_innings);
 IF v_original_score IS DISTINCT FROM v_actual_score THEN RAISE EXCEPTION 'PF106L_SCORE_DRIFT'; END IF;
 v_innings:=CASE WHEN v_final.is_top THEN v_prior.away_innings ELSE v_prior.home_innings END;
 v_total:=CASE WHEN v_final.is_top THEN v_prior.away_runs ELSE v_prior.home_runs END;
 IF jsonb_typeof(v_innings) IS DISTINCT FROM 'array' OR v_total IS NULL OR v_total<0
 OR v_prior.inning NOT BETWEEN 1 AND 100 OR jsonb_array_length(v_innings)>v_prior.inning
 THEN RAISE EXCEPTION 'PF106L_SCORE_DRIFT'; END IF;
 FOR v_value IN SELECT item.value FROM jsonb_array_elements(v_innings) item LOOP
   IF coalesce(v_value::text,'') !~ '^[0-9]+$' THEN RAISE EXCEPTION 'PF106L_SCORE_DRIFT'; END IF;
   v_sum:=v_sum+(v_value::text)::bigint;
 END LOOP;
 IF v_sum IS DISTINCT FROM v_total::bigint THEN RAISE EXCEPTION 'PF106L_SCORE_DRIFT'; END IF;
 -- Prove contiguous recorded versions and a closed, unmixed half.
 SELECT count(*) INTO v_count FROM public.swl_game_events ev
 WHERE ev.game_id=p_game_id AND ev.version BETWEEN 1 AND p_expected_version;
 IF v_count<>p_expected_version OR EXISTS(
   SELECT 1 FROM public.swl_game_events ev WHERE ev.game_id=p_game_id
   AND ev.version BETWEEN 1 AND p_expected_version GROUP BY ev.version HAVING count(*)<>1)
 THEN RAISE EXCEPTION 'PF106L_HISTORY_INCOMPLETE'; END IF;
 SELECT min(ev.version) INTO v_first_version FROM public.swl_game_events ev
 WHERE ev.game_id=p_game_id AND ev.inning=v_final.inning AND ev.is_top=v_final.is_top;
 IF v_first_version IS NULL OR EXISTS(
   SELECT 1 FROM public.swl_game_events ev WHERE ev.game_id=p_game_id
   AND ev.version BETWEEN v_first_version AND p_expected_version
   AND (ev.inning IS DISTINCT FROM v_final.inning OR ev.is_top IS DISTINCT FROM v_final.is_top
      OR ev.batting_team_id IS DISTINCT FROM v_final.batting_team_id
      OR ev.actor_id IS DISTINCT FROM v_actor))
 THEN RAISE EXCEPTION 'PF106L_HISTORY_INCOMPLETE'; END IF;
 FOR v_event IN SELECT ev.* FROM public.swl_game_events ev WHERE ev.game_id=p_game_id
   AND ev.version BETWEEN v_first_version AND p_expected_version ORDER BY ev.version LOOP
   SELECT pe.* INTO STRICT v_pitch FROM public.swl_v56_pitching_events pe
   WHERE pe.game_id=p_game_id AND pe.version=v_event.version;
   v_data:=v_event.event_data;
   IF v_pitch.pitcher_id IS DISTINCT FROM v_owner OR v_pitch.outs IS NULL
   OR v_pitch.walks IS DISTINCT FROM 0 OR v_pitch.strikes_out IS DISTINCT FROM 0
   OR (v_data ? 'pitcher_id' AND v_data->>'pitcher_id' IS DISTINCT FROM v_owner::text)
   OR jsonb_typeof(v_data) IS DISTINCT FROM 'object'
   OR v_data ?| ARRAY['cl_evidence','cl_errorless','cl_reconstruction','appeal_applied_version']
   OR (v_data ? 'errors_added' AND v_data->'errors_added' IS DISTINCT FROM '0'::jsonb)
   OR (v_data ? 'error_only_run_sources' AND v_data->'error_only_run_sources' IS DISTINCT FROM '[]'::jsonb)
   OR coalesce(v_data->>'runs','') !~ '^[0-4]$'
   OR jsonb_typeof(v_data->'scoring_player_ids') IS DISTINCT FROM 'array'
   OR jsonb_array_length(v_data->'scoring_player_ids')<>(v_data->>'runs')::int
   OR coalesce(v_data->>'batter_id','') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
   THEN RAISE EXCEPTION 'PF106L_UNSUPPORTED_EVIDENCE'; END IF;
   v_batter:=(v_data->>'batter_id')::uuid;
   IF v_event.version=p_expected_version THEN
     IF v_outs IS DISTINCT FROM v_prior.outs OR v_bases IS DISTINCT FROM v_prior.swl_base_players
     OR v_pitch.hits IS DISTINCT FROM 0 OR v_pitch.outs NOT BETWEEN 1 AND 3
     OR v_pitch.outs IS DISTINCT FROM (v_data->>'outs_added')::int OR v_outs+v_pitch.outs<>3
     OR v_prior_runs IS DISTINCT FROM coalesce((v_innings->>(v_prior.inning-1))::int,0)
     THEN RAISE EXCEPTION 'PF106L_SNAPSHOT_DRIFT'; END IF;
     -- PF106-A already proved the original scoring source UUIDs against the saved runners.
     v_final_runs:=(v_data->>'runs')::int+(v_plan->>'runs_delta')::int;
     IF jsonb_array_length(v_plan->'retained_scorer_ids')<>v_final_runs
        OR (v_data->>'sf'='1' AND (v_final_runs=0 OR (v_data->>'rbi')::int+(v_plan->>'rbi_delta')::int=0))
     THEN RAISE EXCEPTION 'PF106L_CLASSIFICATION_REVIEW'; END IF;
     FOR v_value IN SELECT item.value FROM jsonb_array_elements(v_plan->'retained_scorer_ids') item LOOP
       v_runner:=(v_value#>>'{}')::uuid;
       IF NOT coalesce(v_runner=ANY(v_bases),false) OR v_ledger ? v_runner::text
       THEN RAISE EXCEPTION 'PF106L_RUN_IDENTITY'; END IF;
       v_ledger:=v_ledger||jsonb_build_object(v_runner::text,jsonb_build_object(
         'pitcher_id',v_owner,'pitcher','EARNED','team','EARNED','version',v_event.version));
     END LOOP;
     EXIT;
   END IF;
   IF v_event.event_type='OUT' THEN
     IF v_pitch.outs IS DISTINCT FROM 1 OR v_pitch.hits IS DISTINCT FROM 0
     OR v_data->'runs' IS DISTINCT FROM '0'::jsonb
     OR v_data->'plate_appearance_completed' IS DISTINCT FROM 'true'::jsonb
     OR v_data ?| ARRAY['first_to','second_to','third_to','runner_id','out_runner_id','out_runner_ids','advance_cause']
     OR coalesce(v_batter=ANY(v_bases),false)
     THEN RAISE EXCEPTION 'PF106L_UNSUPPORTED_EVIDENCE'; END IF;
     v_outs:=v_outs+1;
     IF v_outs>=3 THEN RAISE EXCEPTION 'PF106L_HISTORY_INCOMPLETE'; END IF;
     CONTINUE;
   END IF;
   IF v_event.event_type='COMPOUND_OUT' THEN
     -- PF103 records the incoming state for each compound play. Use it to
     -- verify the replay before accepting any retirement or safe advance.
     SELECT sb.* INTO v_compound FROM swl_private.pf103_before sb
     WHERE sb.game_id=p_game_id AND sb.version=v_event.version;
     IF NOT FOUND THEN RAISE EXCEPTION 'PF106N_COMPOUND_SNAPSHOT'; END IF;
     v_checkpoint:=jsonb_populate_record(NULL::public.swl_live_games,v_compound.prior);
     IF v_checkpoint.id IS DISTINCT FROM p_game_id
     OR v_checkpoint.version IS DISTINCT FROM v_event.version-1
     OR v_checkpoint.inning IS DISTINCT FROM v_event.inning
     OR v_checkpoint.is_top IS DISTINCT FROM v_event.is_top
     OR v_checkpoint.outs IS DISTINCT FROM v_outs
     OR v_checkpoint.swl_base_players IS DISTINCT FROM v_bases
     OR v_checkpoint.swl_ghost_player IS NOT NULL
     OR v_compound.pitcher_id IS DISTINCT FROM v_owner
     THEN RAISE EXCEPTION 'PF106N_COMPOUND_SNAPSHOT'; END IF;

     IF v_data->>'scope' IS DISTINCT FROM 'compound_out'
     OR coalesce(v_data->>'play_kind','') NOT IN ('BATTED_OUT','FIELDER_CHOICE','DOUBLE_PLAY')
     OR v_data->'plate_appearance_completed' IS DISTINCT FROM 'true'::jsonb
     OR v_data->'previous_version' IS DISTINCT FROM to_jsonb(v_event.version-1)
     OR v_data->'runs_before_final_out' IS DISTINCT FROM '[]'::jsonb
     OR v_data->'outs_added' IS DISTINCT FROM to_jsonb(v_pitch.outs)
     OR v_pitch.hits IS DISTINCT FROM 0 OR v_pitch.outs NOT BETWEEN 1 AND 2
     OR v_outs+v_pitch.outs>=3 OR coalesce(v_batter=ANY(v_bases),false)
     OR jsonb_typeof(v_data->'retirements') IS DISTINCT FROM 'array'
     OR jsonb_typeof(v_data->'safe_destinations') IS DISTINCT FROM 'object'
     THEN RAISE EXCEPTION 'PF106N_COMPOUND_EVIDENCE'; END IF;

     v_ids:=ARRAY[v_batter]||v_bases;
     v_retired:=ARRAY[]::int[]; v_retired_ids:=ARRAY[]::uuid[];
     FOR v_value IN SELECT item.value FROM jsonb_array_elements(v_data->'retirements') item LOOP
       IF jsonb_typeof(v_value->'source') IS DISTINCT FROM 'number'
       OR coalesce(v_value->>'source','') !~ '^[0-3]$'
       THEN RAISE EXCEPTION 'PF106N_COMPOUND_EVIDENCE'; END IF;
       v_source:=(v_value->>'source')::int;
       IF v_source=ANY(v_retired) OR v_ids[v_source+1] IS NULL THEN
         RAISE EXCEPTION 'PF106N_COMPOUND_IDENTITY';
       END IF;
       v_retired:=array_append(v_retired,v_source);
       v_retired_ids:=array_append(v_retired_ids,v_ids[v_source+1]);
     END LOOP;
     IF cardinality(v_retired)<>v_pitch.outs
     OR to_jsonb(v_retired_ids) IS DISTINCT FROM v_data->'out_runner_ids'
     OR to_jsonb(v_retired_ids[v_pitch.outs]) IS DISTINCT FROM v_data->'last_out_player_id'
     THEN RAISE EXCEPTION 'PF106N_COMPOUND_IDENTITY'; END IF;

     IF (v_data->'safe_destinations')-ARRAY['0','1','2','3'] <> '{}'::jsonb THEN
       RAISE EXCEPTION 'PF106N_COMPOUND_EVIDENCE';
     END IF;
     v_next:=ARRAY[NULL,NULL,NULL]::uuid[]; v_scored:=ARRAY[]::uuid[]; v_previous:=0;
     FOR v_source IN 0..3 LOOP
       v_value:=v_data->'safe_destinations'->v_source::text;
       IF v_ids[v_source+1] IS NULL OR v_source=ANY(v_retired) THEN
         IF v_value IS NOT NULL THEN RAISE EXCEPTION 'PF106N_COMPOUND_IDENTITY'; END IF;
         CONTINUE;
       END IF;
       IF coalesce(v_value::text,'') !~ '^[1-4]$' THEN RAISE EXCEPTION 'PF106N_COMPOUND_IDENTITY'; END IF;
       v_dest:=(v_value::text)::int;
       IF v_dest<v_source OR v_dest<v_previous OR (v_dest=v_previous AND v_dest<>4)
       THEN RAISE EXCEPTION 'PF106N_COMPOUND_IDENTITY'; END IF;
       v_previous:=v_dest;
       IF v_dest=4 THEN
         v_scored:=array_append(v_scored,v_ids[v_source+1]);
       ELSE
         v_next[v_dest]:=v_ids[v_source+1];
       END IF;
     END LOOP;
     IF to_jsonb(v_scored) IS DISTINCT FROM v_data->'scoring_player_ids'
     THEN RAISE EXCEPTION 'PF106N_COMPOUND_IDENTITY'; END IF;
     v_outs:=v_outs+v_pitch.outs;
   ELSE
     IF v_event.event_type IS DISTINCT FROM 'HIT' OR v_pitch.outs IS DISTINCT FROM 0
     OR v_pitch.hits IS DISTINCT FROM 1 OR coalesce(v_data->>'batter_base','') !~ '^[1-4]$'
     OR coalesce(v_batter=ANY(v_bases),false) THEN RAISE EXCEPTION 'PF106L_UNSUPPORTED_EVIDENCE'; END IF;
     v_next:=ARRAY[NULL,NULL,NULL]::uuid[]; v_scored:=ARRAY[]::uuid[];
     v_dest:=(v_data->>'batter_base')::int;
     IF v_dest=4 THEN v_scored:=array_append(v_scored,v_batter); ELSE v_next[v_dest]:=v_batter; END IF;
     FOR v_source IN 1..3 LOOP
       v_key:=(ARRAY['first_to','second_to','third_to'])[v_source];
       IF v_bases[v_source] IS NULL THEN
         IF v_data->>v_key IS NOT NULL THEN RAISE EXCEPTION 'PF106L_RUN_IDENTITY'; END IF;
         CONTINUE;
       END IF;
       IF coalesce(v_data->>v_key,'') !~ '^[0-3]$' THEN RAISE EXCEPTION 'PF106L_RUN_IDENTITY'; END IF;
       v_dest:=(v_data->>v_key)::int;
       IF v_dest=0 THEN
         v_scored:=array_append(v_scored,v_bases[v_source]);
       ELSE
         IF v_dest<v_source OR v_next[v_dest] IS NOT NULL OR v_data->>'batter_base'='4' THEN
           RAISE EXCEPTION 'PF106L_RUN_IDENTITY';
         END IF;
         v_next[v_dest]:=v_bases[v_source];
       END IF;
     END LOOP;
     SELECT coalesce(array_agg((item.value#>>'{}')::uuid ORDER BY (item.value#>>'{}')::uuid),ARRAY[]::uuid[])
     INTO v_seen FROM jsonb_array_elements(v_data->'scoring_player_ids') item;
     IF v_seen IS DISTINCT FROM (SELECT coalesce(array_agg(x ORDER BY x),ARRAY[]::uuid[]) FROM unnest(v_scored) x)
     THEN RAISE EXCEPTION 'PF106L_RUN_IDENTITY'; END IF;
   END IF;
   FOREACH v_runner IN ARRAY v_scored LOOP
     IF v_ledger ? v_runner::text THEN RAISE EXCEPTION 'PF106L_RUN_IDENTITY'; END IF;
     v_ledger:=v_ledger||jsonb_build_object(v_runner::text,jsonb_build_object(
       'pitcher_id',v_owner,'pitcher','EARNED','team','EARNED','version',v_event.version));
   END LOOP;
   v_prior_runs:=v_prior_runs+cardinality(v_scored); v_bases:=v_next;
 END LOOP;
 v_retained:=v_prior_runs+v_final_runs;
 IF v_retained IS NULL OR v_retained<1 OR (SELECT count(*) FROM jsonb_object_keys(v_ledger))<>v_retained
 THEN RAISE EXCEPTION 'PF106L_NO_RETAINED_RUNS'; END IF;
 RETURN jsonb_build_object('schema',1,'scope','RETAINED_CLEAN_HALF','game_id',p_game_id,
   'original_version',p_expected_version,'inning',v_final.inning,'is_top',v_final.is_top,
   'pitcher_id',v_owner,'retained_runs',v_retained,'runs',v_ledger,'appeal_plan',v_plan,
   'apply_allowed',false);
END;
$body$;$definition$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM 'c10fb686551954a8f52a24236b104e9f'
 OR (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) IS DISTINCT FROM metadata
 THEN RAISE EXCEPTION 'PF106N_METADATA_DRIFT'; END IF;
END $patch$;
COMMIT;
