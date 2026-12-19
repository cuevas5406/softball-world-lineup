-- CANDIDATA PF104: exclusivamente después de PF103 verificada.
-- NO EJECUTAR sin autorización independiente del arquitecto.
BEGIN;
SET LOCAL lock_timeout='5s';
LOCK TABLE public.swl_live_games, public.swl_game_events IN ACCESS EXCLUSIVE MODE;
DO $pf104_patch$
DECLARE target regprocedure := 'swl_private.pf103_record(uuid,bigint,uuid,jsonb)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '2dace026473f79b3eadd2e6af5ab14e3'
 THEN RAISE EXCEPTION 'PF104_FUNCTION_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf104_new$CREATE OR REPLACE FUNCTION swl_private.pf103_record(p_game_id uuid,p_expected_version bigint,p_batter_id uuid,p_data jsonb)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE
 g public.swl_live_games%ROWTYPE;
 team uuid; batter_lineup jsonb; cursor_before integer; turn_number integer; pitcher uuid;
 occ boolean[]; participants integer[]:=ARRAY[0]; retired integer[]:=ARRAY[]::integer[];
 ids uuid[]; moved uuid[]:=ARRAY[NULL,NULL,NULL]::uuid[]; scorers uuid[]:=ARRAY[]::uuid[];
 scoring_sources integer[]:=ARRAY[]::integer[]; before_sources integer[]:=ARRAY[]::integer[];
 retired_ids uuid[]:=ARRAY[]::uuid[];
 x jsonb; kv record; s integer; dest integer; i integer; j integer; n integer; last_source integer;
 kind text; last_kind text; label text; previous integer:=0;
 terminal boolean; runs integer; rbi integer; sf boolean; ab integer; hr integer; ar integer; innings jsonb;
 mixed boolean:=false; hit_bases integer:=0; errors_added integer:=0; rbi_sources integer[]:=ARRAY[]::integer[]; error_runs integer[]:=ARRAY[]::integer[];
BEGIN
 g:=public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
 mixed:=coalesce(p_data->'mixed'='true'::jsonb,false);
 IF g.swl_cancel_requested_by IS NOT NULL OR g.swl_finish_requested_by IS NOT NULL
   OR g.swl_knockout_pending IS NOT NULL OR coalesce(g.swl_home_signed,false)
   OR coalesce(g.swl_away_signed,false) THEN RAISE EXCEPTION 'PF103_GAME_DECISION_PENDING'; END IF;
 IF jsonb_typeof(p_data) IS DISTINCT FROM 'object'
   OR (p_data-(ARRAY['safe_destinations','retirements','runs_before_final_out','rbi','sacrifice_fly','swl_fielding_reviewed','swl_fielding_route'] ||
     CASE WHEN mixed THEN ARRAY['mixed','hit_bases','errors_added','rbi_sources','error_only_run_sources','would_force_out_without_error'] ELSE ARRAY[]::text[] END)) <> '{}'::jsonb
   OR jsonb_typeof(p_data->'safe_destinations') IS DISTINCT FROM 'object'
   OR jsonb_typeof(p_data->'retirements') IS DISTINCT FROM 'array'
   OR jsonb_typeof(p_data->'rbi') IS DISTINCT FROM 'number'
   OR coalesce(p_data->>'rbi','') !~ '^[0-4]$'
   OR jsonb_typeof(p_data->'sacrifice_fly') IS DISTINCT FROM 'boolean'
 THEN RAISE EXCEPTION 'PF103_INVALID_PAYLOAD'; END IF;
 sf:=(p_data->>'sacrifice_fly')::boolean; rbi:=(p_data->>'rbi')::integer;
 n:=jsonb_array_length(p_data->'retirements');
 IF (NOT mixed AND n NOT BETWEEN 1 AND 3) OR (mixed AND n NOT BETWEEN 0 AND 1) OR g.outs+n>3 THEN RAISE EXCEPTION 'PF103_OUT_COUNT'; END IF;
 IF mixed THEN
   IF sf OR jsonb_typeof(p_data->'hit_bases') IS DISTINCT FROM 'number'
    OR coalesce(p_data->>'hit_bases','') !~ '^[0-3]$'
    OR p_data->'errors_added' IS NULL OR p_data->'errors_added' NOT IN ('0'::jsonb,'1'::jsonb)
    OR jsonb_typeof(p_data->'rbi_sources') IS DISTINCT FROM 'array'
    OR jsonb_typeof(p_data->'error_only_run_sources') IS DISTINCT FROM 'array'
    OR jsonb_typeof(p_data->'would_force_out_without_error') IS DISTINCT FROM 'boolean'
   THEN RAISE EXCEPTION 'PF104_MIXED_PAYLOAD'; END IF;
   hit_bases:=(p_data->>'hit_bases')::integer; errors_added:=(p_data->>'errors_added')::integer;
   IF (errors_added=0 AND (hit_bases=0 OR n=0))
     OR (hit_bases>0 AND p_data->'would_force_out_without_error'='true'::jsonb)
   THEN RAISE EXCEPTION 'PF104_INVALID_CLASSIFICATION'; END IF;
 END IF;
 terminal:=g.outs+n=3;
 team:=CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END;
 SELECT l.lineup INTO STRICT batter_lineup FROM public.swl_game_lineups l
 WHERE l.game_id=g.id AND l.team_id=team FOR SHARE;
 IF jsonb_typeof(batter_lineup) IS DISTINCT FROM 'array'
    OR jsonb_array_length(batter_lineup) NOT BETWEEN 9 AND 13 THEN RAISE EXCEPTION 'PF103_LINEUP'; END IF;
 SELECT t.next_order INTO cursor_before FROM public.swl_game_batting_turns t
 WHERE t.game_id=g.id AND t.team_id=team FOR UPDATE;
 turn_number:=coalesce(cursor_before,1);
 IF turn_number NOT BETWEEN 1 AND jsonb_array_length(batter_lineup) OR p_batter_id IS NULL
   OR batter_lineup->(turn_number-1)->>'player_id' IS DISTINCT FROM p_batter_id::text
 THEN RAISE EXCEPTION 'PF103_WRONG_BATTER'; END IF;
 SELECT l.pitcher_id INTO STRICT pitcher FROM public.swl_game_lineups l
 WHERE l.game_id=g.id AND l.team_id=CASE WHEN g.is_top THEN g.home_team_id ELSE g.away_team_id END FOR SHARE;
 IF pitcher IS NULL THEN RAISE EXCEPTION 'PF103_PITCHER_REQUIRED'; END IF;
 occ:=public.swl_v56_base_occupancy(g.bases_state);
 PERFORM public.swl_v56_validate_base_players(occ,g.swl_base_players);
 IF p_batter_id=ANY(g.swl_base_players) THEN RAISE EXCEPTION 'PF103_BATTER_ON_BASE'; END IF;
 ids:=ARRAY[p_batter_id]||g.swl_base_players;
 FOR i IN 1..3 LOOP
   IF occ[i] THEN
     IF g.swl_base_players[i] IS NULL THEN RAISE EXCEPTION 'PF103_RUNNER_ID_REQUIRED'; END IF;
     participants:=array_append(participants,i);
   END IF;
 END LOOP;
 FOR x IN SELECT value FROM jsonb_array_elements(p_data->'retirements') LOOP
   IF jsonb_typeof(x) IS DISTINCT FROM 'object' OR (x-ARRAY['source','at_base','kind']) <> '{}'::jsonb
     OR jsonb_typeof(x->'source') IS DISTINCT FROM 'number' OR coalesce(x->>'source','') !~ '^[0-3]$'
     OR jsonb_typeof(x->'at_base') IS DISTINCT FROM 'number' OR coalesce(x->>'at_base','') !~ '^[0-4]$'
     OR coalesce(x->>'kind','') NOT IN ('FORCE','BEFORE_FIRST','TAG','CATCH')
   THEN RAISE EXCEPTION 'PF103_INVALID_RETIREMENT'; END IF;
   s:=(x->>'source')::integer; dest:=(x->>'at_base')::integer; kind:=x->>'kind';
   IF mixed AND (kind='CATCH' OR (hit_bases>0 AND kind IN ('FORCE','BEFORE_FIRST'))
     OR (hit_bases>0 AND s=0 AND (kind<>'TAG' OR dest<hit_bases)))
   THEN RAISE EXCEPTION 'PF104_HIT_RETIREMENT'; END IF;
   IF NOT s=ANY(participants) OR s=ANY(retired) THEN RAISE EXCEPTION 'PF103_RETIRED_SOURCE'; END IF;
   IF kind='CATCH' AND (s<>0 OR dest<>0 OR cardinality(retired)>0)
      OR kind='BEFORE_FIRST' AND (s<>0 OR dest<>1)
      OR kind='TAG' AND (dest<1 OR dest<s)
      OR kind='FORCE' AND (s=0 OR dest<>s+1)
   THEN RAISE EXCEPTION 'PF103_RETIREMENT_KIND'; END IF;
   IF kind='FORCE' THEN
     FOR j IN 0..s-1 LOOP
       IF NOT j=ANY(participants) OR j=ANY(retired) THEN RAISE EXCEPTION 'PF103_FORCE_REMOVED'; END IF;
     END LOOP;
   END IF;
   retired:=array_append(retired,s); retired_ids:=array_append(retired_ids,ids[s+1]);
   last_source:=s; last_kind:=kind;
 END LOOP;
 FOR kv IN SELECT key,value FROM jsonb_each(p_data->'safe_destinations') LOOP
   IF kv.key !~ '^[0-3]$' OR jsonb_typeof(kv.value) IS DISTINCT FROM 'number' OR kv.value::text !~ '^[1-4]$'
   THEN RAISE EXCEPTION 'PF103_DESTINATION'; END IF;
   s:=kv.key::integer;
   IF NOT s=ANY(participants) OR s=ANY(retired) THEN RAISE EXCEPTION 'PF103_DESTINATION_SOURCE'; END IF;
 END LOOP;
 FOR i IN 0..3 LOOP
   IF NOT i=ANY(participants) OR i=ANY(retired) THEN CONTINUE; END IF;
   dest:=(p_data->'safe_destinations'->>i::text)::integer;
   IF dest IS NULL OR dest<i OR dest<previous OR (dest=previous AND dest<>4)
   THEN RAISE EXCEPTION 'PF103_DESTINATION_ORDER'; END IF;
   previous:=dest;
   IF dest=4 THEN scoring_sources:=array_append(scoring_sources,i);
   ELSE moved[dest]:=ids[i+1]; END IF;
 END LOOP;
 IF mixed AND hit_bases>0 AND NOT 0=ANY(retired) AND
   coalesce((p_data->'safe_destinations'->>'0')::integer,0)<hit_bases
 THEN RAISE EXCEPTION 'PF104_HIT_DESTINATION'; END IF;
 IF terminal THEN
   IF last_kind IN ('FORCE','BEFORE_FIRST','CATCH') THEN
     IF p_data ? 'runs_before_final_out' AND p_data->'runs_before_final_out' IS DISTINCT FROM '[]'::jsonb
     THEN RAISE EXCEPTION 'PF103_RUNS_BLOCKED'; END IF;
     scoring_sources:=ARRAY[]::integer[];
   ELSE
     IF jsonb_typeof(p_data->'runs_before_final_out') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'PF103_TIME_REQUIRED'; END IF;
     FOR x IN SELECT value FROM jsonb_array_elements(p_data->'runs_before_final_out') LOOP
       IF jsonb_typeof(x) IS DISTINCT FROM 'number' OR x::text !~ '^[0-3]$'
       THEN RAISE EXCEPTION 'PF103_TIME_SOURCE'; END IF;
       s:=x::text::integer;
       IF NOT s=ANY(scoring_sources) OR s=ANY(before_sources) OR s<=last_source
       THEN RAISE EXCEPTION 'PF103_TIME_SOURCE'; END IF;
       before_sources:=array_append(before_sources,s);
     END LOOP;
     FOREACH s IN ARRAY before_sources LOOP
       FOREACH j IN ARRAY scoring_sources LOOP
         IF j>s AND NOT j=ANY(before_sources) THEN RAISE EXCEPTION 'PF103_TIME_ORDER'; END IF;
       END LOOP;
     END LOOP;
     scoring_sources:=before_sources;
   END IF;
   moved:=ARRAY[NULL,NULL,NULL]::uuid[];
 ELSIF p_data ? 'runs_before_final_out' THEN RAISE EXCEPTION 'PF103_TIME_NOT_TERMINAL';
 END IF;
 FOREACH s IN ARRAY scoring_sources LOOP scorers:=array_append(scorers,ids[s+1]); END LOOP;
 runs:=cardinality(scorers);
 IF mixed THEN
   FOR x IN SELECT value FROM jsonb_array_elements(p_data->'rbi_sources') LOOP
     IF jsonb_typeof(x) IS DISTINCT FROM 'number' OR x::text !~ '^[0-3]$' THEN RAISE EXCEPTION 'PF104_RBI_SOURCE'; END IF;
     s:=x::text::integer;
     IF NOT s=ANY(scoring_sources) OR s=ANY(rbi_sources) THEN RAISE EXCEPTION 'PF104_RBI_SOURCE'; END IF;
     rbi_sources:=array_append(rbi_sources,s);
   END LOOP;
   FOR x IN SELECT value FROM jsonb_array_elements(p_data->'error_only_run_sources') LOOP
     IF jsonb_typeof(x) IS DISTINCT FROM 'number' OR x::text !~ '^[0-3]$' THEN RAISE EXCEPTION 'PF104_ERROR_RUN'; END IF;
     s:=x::text::integer;
     IF errors_added=0 OR NOT s=ANY(scoring_sources) OR s=ANY(rbi_sources) OR s=ANY(error_runs)
     THEN RAISE EXCEPTION 'PF104_ERROR_RUN'; END IF;
     error_runs:=array_append(error_runs,s);
   END LOOP;
   IF rbi<>cardinality(rbi_sources) THEN RAISE EXCEPTION 'PF104_RBI_COUNT'; END IF;
 END IF;
 -- Explicit scoring judgement. Never manufacture RBI or a sacrifice from the route.
 IF rbi>runs OR (n>=2 AND EXISTS(SELECT 1 FROM jsonb_array_elements(p_data->'retirements') r WHERE r->>'kind'='FORCE') AND rbi<>0)
 OR (sf AND (p_data->'retirements'->0->>'kind'<>'CATCH' OR runs=0 OR g.outs=2 OR rbi=0))
 OR (NOT sf AND p_data->'retirements'->0->>'kind'='CATCH' AND runs>0)
 THEN RAISE EXCEPTION 'PF103_SCORING_CLASSIFICATION'; END IF;
 ab:=CASE WHEN sf THEN 0 ELSE 1 END;
 label:=CASE WHEN mixed THEN 'MIXED_BATTED' WHEN n=3 THEN 'TRIPLE_PLAY' WHEN n=2 THEN 'DOUBLE_PLAY'
   WHEN NOT 0=ANY(retired) THEN 'FIELDER_CHOICE' ELSE 'BATTED_OUT' END;
 hr:=g.home_runs+CASE WHEN g.is_top THEN 0 ELSE runs END;
 ar:=g.away_runs+CASE WHEN g.is_top THEN runs ELSE 0 END;
 innings:=CASE WHEN runs=0 THEN jsonb_build_object('home_innings',g.home_innings,'away_innings',g.away_innings)
 ELSE public.swl_v53_inning_delta(g.home_innings,g.away_innings,g.inning,g.is_top,g.home_runs,g.away_runs,hr,ar) END;
 INSERT INTO swl_private.pf103_before(game_id,version,prior,runners,cursor_before,pitcher_id)
 VALUES(g.id,g.version+1,to_jsonb(g),(SELECT to_jsonb(r) FROM public.swl_v56_runner_identity r
   WHERE r.game_id=g.id AND r.game_version=g.version),cursor_before,pitcher);
 UPDATE public.swl_live_games SET
   outs=CASE WHEN terminal THEN 0 ELSE g.outs+n END, balls=0,strikes=0,
   inning=g.inning+CASE WHEN terminal AND NOT g.is_top THEN 1 ELSE 0 END,
   is_top=CASE WHEN terminal THEN NOT g.is_top ELSE g.is_top END,
   bases_state=jsonb_build_object('first',moved[1] IS NOT NULL,'second',moved[2] IS NOT NULL,'third',moved[3] IS NOT NULL),
   swl_base_players=moved,swl_ghost_player=CASE WHEN g.swl_ghost_player=ANY(moved) THEN g.swl_ghost_player END,
   home_hits=g.home_hits+CASE WHEN mixed AND NOT g.is_top AND hit_bases>0 THEN 1 ELSE 0 END,
   away_hits=g.away_hits+CASE WHEN mixed AND g.is_top AND hit_bases>0 THEN 1 ELSE 0 END,
   home_errors=g.home_errors+CASE WHEN mixed AND g.is_top THEN errors_added ELSE 0 END,
   away_errors=g.away_errors+CASE WHEN mixed AND NOT g.is_top THEN errors_added ELSE 0 END,
   home_runs=hr,away_runs=ar,home_innings=innings->'home_innings',away_innings=innings->'away_innings',
   version=g.version+1,updated_at=now() WHERE id=g.id;
 INSERT INTO public.swl_game_batting_turns(game_id,team_id,next_order,updated_at)
 VALUES(g.id,team,turn_number%jsonb_array_length(batter_lineup)+1,now())
 ON CONFLICT(game_id,team_id) DO UPDATE SET next_order=excluded.next_order,updated_at=excluded.updated_at;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,auth.uid(),team,g.inning,g.is_top,'COMPOUND_OUT',
 jsonb_build_object('scope','compound_out','play_kind',label,'previous_version',g.version,'batter_id',p_batter_id,
 'pitcher_id',pitcher,'batting_order',turn_number,'outs_added',n,'runs',runs,'rbi',rbi,'ab',ab,'sf',CASE WHEN sf THEN 1 ELSE 0 END,
 'plate_appearance_completed',true,'out_runner_ids',to_jsonb(retired_ids),'last_out_player_id',retired_ids[n],
 'scoring_player_ids',to_jsonb(scorers),'retirements',p_data->'retirements','safe_destinations',p_data->'safe_destinations',
 'runs_before_final_out',to_jsonb(before_sources),'compound_undo_available',true)
 || CASE WHEN mixed THEN jsonb_build_object('scope','mixed_batted','batter_base',hit_bases,
 'errors_added',errors_added,'rbi_sources',to_jsonb(rbi_sources),'error_only_run_sources',to_jsonb(error_runs),
 'would_force_out_without_error',p_data->'would_force_out_without_error') ELSE '{}'::jsonb END,g.version+1);
 PERFORM public.swl_v56_accumulate_pitching(g,pitcher,CASE WHEN mixed AND hit_bases>0 THEN 'HIT' ELSE 'OUT' END);
 PERFORM public.swl_v56_close_after_play(g);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','COMPOUND_OUT','outs_added',n,'half_ended',terminal);
END;
$body$$pf104_new$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM 'a2cbdcda731f3231c1c1fab6357ad8cb'
 OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target)
 THEN RAISE EXCEPTION 'PF104_FUNCTION_METADATA_DRIFT %',target; END IF;
END $pf104_patch$;

DO $pf104_patch$
DECLARE target regprocedure := 'swl_private.pf103_undo(public.swl_live_games,public.swl_game_events,uuid)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '50dd5a2eedb0c36d403756f0dca8db3d'
 THEN RAISE EXCEPTION 'PF104_FUNCTION_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf104_new$CREATE OR REPLACE FUNCTION swl_private.pf103_undo(g public.swl_live_games,e public.swl_game_events,actor uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $undo$
DECLARE
 saved swl_private.pf103_before%ROWTYPE; prior public.swl_live_games%ROWTYPE;
 p public.swl_v56_pitching_events%ROWTYPE; team uuid; cursor_now integer; cursor_expected integer; n integer; mixed boolean; hit_count integer:=0; error_count integer:=0;
BEGIN
 IF actor IS NULL OR actor IS DISTINCT FROM auth.uid()
   OR e.game_id IS DISTINCT FROM g.id OR e.version IS DISTINCT FROM g.version
   OR e.event_type IS DISTINCT FROM 'COMPOUND_OUT' OR e.event_data->'compound_undo_available' IS DISTINCT FROM 'true'::jsonb
   OR g.status NOT IN ('IN_PROGRESS','FINAL') OR coalesce(g.swl_home_signed,false) OR coalesce(g.swl_away_signed,false)
   OR g.swl_cancel_requested_by IS NOT NULL OR g.swl_finish_requested_by IS NOT NULL OR g.swl_knockout_pending IS NOT NULL
 THEN RAISE EXCEPTION 'PF103_UNDO_STATE'; END IF;
 SELECT * INTO STRICT saved FROM swl_private.pf103_before WHERE game_id=g.id AND version=e.version;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,saved.prior);
 team:=CASE WHEN prior.is_top THEN prior.away_team_id ELSE prior.home_team_id END;
 IF prior.id IS DISTINCT FROM g.id OR prior.version IS DISTINCT FROM g.version-1
   OR prior.status IS DISTINCT FROM 'IN_PROGRESS' OR e.batting_team_id IS DISTINCT FROM team
   OR e.actor_id IS DISTINCT FROM actor
   OR actor IS DISTINCT FROM (CASE WHEN prior.is_top THEN g.away_manager_id ELSE g.home_manager_id END)
   OR public.swl_can_manage_roster(team) IS DISTINCT FROM true
 THEN RAISE EXCEPTION 'PF103_UNDO_NOT_ALLOWED' USING ERRCODE='42501'; END IF;
 mixed:=coalesce(e.event_data->>'play_kind'='MIXED_BATTED',false);
 IF mixed THEN
    IF coalesce(e.event_data->>'batter_base','') !~ '^[0-3]$' OR
       coalesce(e.event_data->>'errors_added','') !~ '^[0-1]$' THEN RAISE EXCEPTION 'PF104_UNDO_PAYLOAD'; END IF;
    hit_count:=CASE WHEN (e.event_data->>'batter_base')::integer>0 THEN 1 ELSE 0 END;
    error_count:=(e.event_data->>'errors_added')::integer;
 END IF;
 IF g.home_hits IS DISTINCT FROM (prior.home_hits+CASE WHEN NOT prior.is_top THEN hit_count ELSE 0 END)
   OR g.away_hits IS DISTINCT FROM (prior.away_hits+CASE WHEN prior.is_top THEN hit_count ELSE 0 END)
   OR g.home_errors IS DISTINCT FROM (prior.home_errors+CASE WHEN prior.is_top THEN error_count ELSE 0 END)
   OR g.away_errors IS DISTINCT FROM (prior.away_errors+CASE WHEN NOT prior.is_top THEN error_count ELSE 0 END)
 THEN RAISE EXCEPTION 'PF103_UNDO_SCORE'; END IF;
 SELECT next_order INTO cursor_now FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=team FOR UPDATE;
 SELECT coalesce(saved.cursor_before,1)%jsonb_array_length(l.lineup)+1 INTO cursor_expected
 FROM public.swl_game_lineups l WHERE l.game_id=g.id AND l.team_id=team;
 IF cursor_expected IS NULL OR cursor_now IS DISTINCT FROM cursor_expected THEN RAISE EXCEPTION 'PF103_UNDO_CURSOR'; END IF;
 n:=(e.event_data->>'outs_added')::integer;
 SELECT * INTO STRICT p FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=e.version FOR UPDATE;
 IF (NOT mixed AND n NOT BETWEEN 1 AND 3) OR (mixed AND n NOT BETWEEN 0 AND 1) OR p.outs IS DISTINCT FROM n OR p.pitcher_id IS DISTINCT FROM saved.pitcher_id
   OR p.hits<>hit_count OR p.walks<>0 OR p.strikes_out<>0 THEN RAISE EXCEPTION 'PF103_UNDO_PITCHING'; END IF;
 UPDATE public.swl_live_games SET
   inning=prior.inning,is_top=prior.is_top,status=prior.status,balls=prior.balls,strikes=prior.strikes,outs=prior.outs,
   bases_state=prior.bases_state,swl_base_players=prior.swl_base_players,swl_ghost_player=prior.swl_ghost_player,
   home_hits=prior.home_hits,away_hits=prior.away_hits,home_errors=prior.home_errors,away_errors=prior.away_errors,
   home_runs=prior.home_runs,away_runs=prior.away_runs,home_innings=prior.home_innings,away_innings=prior.away_innings,
   swl_finish_reason=prior.swl_finish_reason,swl_final_half_completed=prior.swl_final_half_completed,
   version=g.version+1,updated_at=now() WHERE id=g.id;
 DELETE FROM public.swl_v56_runner_identity WHERE game_id=g.id;
 IF saved.runners IS NOT NULL THEN
  INSERT INTO public.swl_v56_runner_identity SELECT * FROM jsonb_populate_record(NULL::public.swl_v56_runner_identity,
    saved.runners||jsonb_build_object('game_version',g.version+1));
 END IF;
 IF saved.cursor_before IS NULL THEN
   DELETE FROM public.swl_game_batting_turns WHERE game_id=g.id AND team_id=team;
 ELSE
   UPDATE public.swl_game_batting_turns SET next_order=saved.cursor_before,updated_at=now() WHERE game_id=g.id AND team_id=team;
 END IF;
 DELETE FROM public.swl_v56_pitching_events WHERE game_id=g.id AND version=e.version;
 INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
 VALUES(g.id,actor,team,prior.inning,prior.is_top,'UNDO_OUT',
 jsonb_build_object('reverts_type','COMPOUND_OUT','reverts_version',e.version,'previous_version',g.version,'pitching_credit',to_jsonb(p)),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','UNDO_OUT','outs',prior.outs);
END;
$undo$$pf104_new$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM 'd37240b109a0347be780ef7749032266'
 OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target)
 THEN RAISE EXCEPTION 'PF104_FUNCTION_METADATA_DRIFT %',target; END IF;
END $pf104_patch$;

DO $pf104_patch$
DECLARE target regprocedure := 'public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '9099019dfc31656f701a735034bf1e58'
 THEN RAISE EXCEPTION 'PF104_FUNCTION_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf104_new$CREATE OR REPLACE FUNCTION public.swl_v59_record_fielding_play(p_game_id uuid, p_expected_version bigint, p_action text, p_batter_id uuid, p_data jsonb, p_credits jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  g public.swl_live_games%ROWTYPE;
  defense public.swl_game_lineups%ROWTYPE;
  event public.swl_game_events%ROWTYPE;
  credit jsonb;
  player_id uuid;
  position text;
  seen uuid[] := ARRAY[]::uuid[];
  canonical jsonb := '[]'::jsonb;
  putouts integer := 0;
  errors integer := 0;
  actual_outs integer;
  expected_event_type text := p_action;
  actor uuid := auth.uid();
BEGIN
  IF actor IS NULL THEN
    RAISE EXCEPTION 'SWL_V59_AUTH_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_action IS NULL OR p_action NOT IN (
    'OUT', 'DOUBLE_PLAY', 'ERROR', 'HIT_WITH_OUT', 'RUNNER_OUT', 'SACRIFICE_FLY', 'COMPOUND_OUT', 'MIXED_BATTED'
  ) OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR (p_data ?| ARRAY['fielding_credits','mixed','errors_added']) OR
     jsonb_typeof(p_credits) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'SWL_V59_FIELDING_INVALID' USING ERRCODE = '22023';
  END IF;
  IF jsonb_array_length(p_credits) NOT BETWEEN (CASE WHEN p_action IN ('COMPOUND_OUT','MIXED_BATTED') THEN 0 ELSE 1 END) AND 10 THEN
    RAISE EXCEPTION 'SWL_V59_FIELDING_COUNT' USING ERRCODE = '22023';
  END IF;

  -- Reuses the engine's authenticated manager, live status and version checks.
  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  SELECT l.* INTO STRICT defense FROM public.swl_game_lineups l
    WHERE l.game_id = g.id
      AND l.team_id = CASE WHEN g.is_top THEN g.home_team_id ELSE g.away_team_id END
    FOR SHARE;

  FOR credit IN SELECT value FROM jsonb_array_elements(p_credits) LOOP
    IF jsonb_typeof(credit) IS DISTINCT FROM 'object'
      OR NOT (credit ?& ARRAY['player_id','position','putouts','assist','errors'])
      OR (credit - ARRAY['player_id','position','putouts','assist','errors']) <> '{}'::jsonb
      OR coalesce(credit->>'player_id','') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
      OR coalesce(credit->>'putouts','') !~ '^[0-3]$'
      OR jsonb_typeof(credit->'putouts') IS DISTINCT FROM 'number'
      OR jsonb_typeof(credit->'assist') IS DISTINCT FROM 'boolean'
      OR credit->'errors' NOT IN ('0'::jsonb,'1'::jsonb) THEN
      RAISE EXCEPTION 'SWL_V59_FIELDING_INVALID' USING ERRCODE = '22023';
    END IF;
    player_id := (credit->>'player_id')::uuid;
    position := credit->>'position';
    IF player_id = ANY(seen)
       OR position IS NULL OR position NOT IN ('P','C','1B','2B','3B','SS','LF','CF','RF','SF')
       OR (CASE WHEN position = 'P' THEN defense.pitcher_id IS DISTINCT FROM player_id
               ELSE (defense.defensive_positions->>player_id::text) IS DISTINCT FROM position
           END) THEN
      RAISE EXCEPTION 'SWL_V59_FIELDER_NOT_ACTIVE' USING ERRCODE = '22023';
    END IF;
    seen := array_append(seen, player_id);
    putouts := putouts + (credit->>'putouts')::integer;
    errors := errors + (credit->>'errors')::integer;
    canonical := canonical || jsonb_build_array(jsonb_build_object(
      'player_id',player_id,'position',position,'putouts',(credit->>'putouts')::integer,
      'assist',(credit->>'assist')::boolean,'errors',(credit->>'errors')::integer
    ));
    IF (credit->>'assist')::boolean AND p_action = 'ERROR'
       AND coalesce(credit->>'putouts','0') = '0'
       AND (credit->>'errors')::integer > 0 THEN
      RAISE EXCEPTION 'SWL_V59_FIELDING_CONFLICT' USING ERRCODE = '22023';
    END IF;
  END LOOP;

  IF putouts > 3 OR (p_action = 'DOUBLE_PLAY' AND putouts > 2)
      OR errors > 1 OR (errors > 0 AND p_action NOT IN ('ERROR','MIXED_BATTED')) THEN
    RAISE EXCEPTION 'SWL_V59_FIELDING_TOTAL' USING ERRCODE = '22023';
  END IF;

  CASE p_action
    WHEN 'OUT' THEN
      PERFORM public.swl_v56_record_plate_action(g.id,g.version,p_action,p_batter_id);
    WHEN 'DOUBLE_PLAY' THEN
      IF p_data ? 'advances' THEN
        PERFORM public.swl_v57_double_play_advanced(
          g.id,g.version,(p_data->>'source')::integer,p_data->'advances',p_data->>'third_out');
      ELSE
        PERFORM public.swl_v57_double_play(g.id,g.version,(p_data->>'source')::integer);
      END IF;
    WHEN 'ERROR' THEN
      IF p_data ? 'cl_evidence' THEN
        PERFORM public.swl_v57_defensive_error_with_cl(g.id,g.version,p_action,p_batter_id,p_data);
      ELSE
        PERFORM public.swl_v57_defensive_error(g.id,g.version,p_action,p_batter_id,p_data);
      END IF;
    WHEN 'MIXED_BATTED' THEN
      expected_event_type := 'COMPOUND_OUT';
      PERFORM swl_private.pf103_record(g.id,g.version,p_batter_id,p_data||jsonb_build_object('mixed',true,'errors_added',errors));
    WHEN 'COMPOUND_OUT' THEN
      PERFORM swl_private.pf103_record(g.id,g.version,p_batter_id,p_data);
    WHEN 'HIT_WITH_OUT' THEN
      expected_event_type := 'HIT';
      PERFORM public.swl_v57_batted_ball(g.id,g.version,p_action,p_batter_id,p_data);
    ELSE
      PERFORM public.swl_v56_special_play(g.id,g.version,p_action,p_batter_id,p_data);
  END CASE;

  SELECT e.* INTO STRICT event FROM public.swl_game_events e
    WHERE e.game_id=g.id AND e.version=g.version+1 AND e.actor_id=actor
      AND e.event_type::text=expected_event_type FOR UPDATE;
  actual_outs := coalesce((event.event_data->>'outs_added')::integer,
    (event.event_data->>'outs')::integer,
    CASE expected_event_type WHEN 'DOUBLE_PLAY' THEN 2 WHEN 'OUT' THEN 1
      WHEN 'RUNNER_OUT' THEN 1 WHEN 'SACRIFICE_FLY' THEN 1 ELSE 0 END);
  IF putouts > actual_outs OR
    (actual_outs = 0 AND NOT (p_action = 'ERROR' AND errors = 1) AND EXISTS (
      SELECT FROM jsonb_array_elements(p_credits) c WHERE c->'assist'='true'::jsonb
    )) OR jsonb_typeof(event.event_data) IS DISTINCT FROM 'object'
    OR event.event_data ? 'fielding_credits' THEN
    RAISE EXCEPTION 'SWL_V59_FIELDING_EVENT_MISMATCH' USING ERRCODE = '22023';
  END IF;

  IF p_data->'swl_fielding_reviewed' = 'true'::jsonb
      AND putouts = actual_outs AND (p_action <> 'ERROR' OR errors = 1) THEN
    SELECT jsonb_agg(value || '{"reviewed":true}'::jsonb ORDER BY ordinality)
    INTO canonical FROM jsonb_array_elements(canonical) WITH ORDINALITY;
  END IF;
  IF p_data ? 'swl_fielding_route' AND putouts = actual_outs AND actual_outs > 0 THEN
    IF jsonb_typeof(p_data->'swl_fielding_route') IS DISTINCT FROM 'array'
    THEN RAISE EXCEPTION 'PF87_INVALID_ROUTE' USING ERRCODE='22023'; END IF;
    IF jsonb_array_length(p_data->'swl_fielding_route') NOT BETWEEN 1 AND 10
      OR EXISTS (
        SELECT FROM jsonb_array_elements_text(p_data->'swl_fielding_route') r(pos)
        WHERE NOT EXISTS (SELECT FROM jsonb_array_elements(canonical) c
                          WHERE c->>'position'=r.pos)
      )
      OR NOT EXISTS (
        SELECT FROM jsonb_array_elements(canonical) c
        WHERE c->>'position'=(p_data->'swl_fielding_route'->>-1)
          AND (c->>'putouts')::integer > 0
      )
    THEN RAISE EXCEPTION 'PF87_INVALID_ROUTE' USING ERRCODE='22023'; END IF;
    UPDATE public.swl_game_events
    SET event_data=jsonb_set(event_data,'{swl_fielding_route}',p_data->'swl_fielding_route')
    WHERE id=event.id;
  END IF;
  INSERT INTO swl_private.v59_fielding_event(event_id, credits)
    VALUES (event.id, canonical);
  RETURN jsonb_build_object('game_id',g.id,'version',event.version);
END;
$function$$pf104_new$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '9c07f4098ce8660dd2ab0d8d5c3422b1'
 OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target)
 THEN RAISE EXCEPTION 'PF104_FUNCTION_METADATA_DRIFT %',target; END IF;
END $pf104_patch$;

DO $pf104_patch$
DECLARE target regprocedure := 'public.swl_v53_batting_stats(uuid)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '5d2505d63d2b48ed511c91a2bbd297a1'
 THEN RAISE EXCEPTION 'PF104_FUNCTION_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf104_new$CREATE OR REPLACE FUNCTION public.swl_v53_batting_stats(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid:=auth.uid(); g public.swl_live_games%rowtype; output jsonb;
begin
 if uid is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 select * into g from public.swl_live_games where id=p_game_id;
 if not found then raise exception 'GAME_NOT_FOUND'; end if;
 if uid is distinct from g.home_manager_id and uid is distinct from g.away_manager_id then
 raise exception 'NOT_GAME_MANAGER' using errcode='42501'; end if;
 with tagged as (
 select e.event_type,e.event_data, e.batting_team_id,
 (e.event_data->>'batter_id')::uuid as player_id,
 coalesce((e.event_data->>'plate_appearance_completed')::boolean,false) as completed,
 (e.event_data->>'batter_base')::int as hit_bases
 from public.swl_game_events e
 where e.game_id=p_game_id and e.event_data ? 'batter_id'
   and e.version <= g.version
   and not exists (
     select 1 from public.swl_game_events correction
     where correction.game_id=e.game_id
       and correction.event_type='UNDO_OUT'
       and correction.version<=g.version
       and correction.event_data->>'reverts_version'=e.version::text
   )
 ), grouped as (
 select player_id,batting_team_id,
 count(*) filter(where (event_type='HIT' or (event_type='COMPOUND_OUT' and event_data->>'play_kind'='MIXED_BATTED')) and hit_bases between 1 and 4)::int as hits,
 count(*) filter(where (event_type='HIT' or (event_type='COMPOUND_OUT' and event_data->>'play_kind'='MIXED_BATTED')) and hit_bases=1)::int as singles,
 count(*) filter(where (event_type='HIT' or (event_type='COMPOUND_OUT' and event_data->>'play_kind'='MIXED_BATTED')) and hit_bases=2)::int as doubles,
 count(*) filter(where (event_type='HIT' or (event_type='COMPOUND_OUT' and event_data->>'play_kind'='MIXED_BATTED')) and hit_bases=3)::int as triples,
 count(*) filter(where (event_type='HIT' or (event_type='COMPOUND_OUT' and event_data->>'play_kind'='MIXED_BATTED')) and hit_bases=4)::int as home_runs,
 count(*) filter(where event_type='BALL' and completed)::int as walks,
 count(*) filter(where event_type='STRIKE' and completed)::int as strikeouts,
 count(*) filter(where event_type='HIT' or (event_type in ('STRIKE','OUT') and completed) or (event_type='COMPOUND_OUT' and event_data->>'ab'='1' and completed))::int as at_bats,
 count(*) filter(where event_type='HIT' or completed)::int as plate_appearances
 from tagged group by player_id,batting_team_id
 )
 select coalesce(jsonb_agg(to_jsonb(grouped) order by batting_team_id,player_id),'[]'::jsonb)
 into output from grouped;
 return output;
end $function$$pf104_new$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '9ff05a61f08bc2c00365c6e268058104'
 OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target)
 THEN RAISE EXCEPTION 'PF104_FUNCTION_METADATA_DRIFT %',target; END IF;
END $pf104_patch$;

DO $pf104_patch$
DECLARE target regprocedure := 'swl_private.game_batting(uuid,uuid)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '32e60fe4f08094ccbea24c31052b9694'
 THEN RAISE EXCEPTION 'PF104_FUNCTION_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf104_new$CREATE OR REPLACE FUNCTION swl_private.game_batting(p_game uuid, p_player uuid DEFAULT NULL::uuid)
 RETURNS TABLE(player_id uuid, team_id uuid, ab bigint, h bigint, doubles bigint, triples bigint, hr bigint, rbi bigint, bb bigint, k bigint, sf bigint, r bigint)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with official_game as (
    select * from public.swl_live_games where id=p_game and status='OFFICIAL'
  ), active_events as (
    select e.* from public.swl_game_events e join official_game g on g.id=e.game_id
    where e.version <= g.version
      and e.batting_team_id in (g.home_team_id,g.away_team_id)
      and not exists (select 1 from public.swl_game_events correction
        where correction.game_id=e.game_id and correction.event_type='UNDO_OUT'
          and correction.version <= g.version
          and correction.event_data->>'reverts_version'=e.version::text)
  ), batting as (
    select p.id as player_id,e.batting_team_id as team_id,
      count(*) filter(where event_type in ('HIT','ERROR','DOUBLE_PLAY','OUT')
         or (event_type='STRIKE' and event_data->>'plate_appearance_completed'='true')
         or (event_type='COMPOUND_OUT' and event_data->>'ab'='1')) as ab,
      count(*) filter(where event_type='HIT' or (event_type='COMPOUND_OUT' and event_data->>'play_kind'='MIXED_BATTED' and event_data->>'batter_base' in ('1','2','3'))) as h,
      count(*) filter(where (event_type='HIT' or (event_type='COMPOUND_OUT' and event_data->>'play_kind'='MIXED_BATTED')) and event_data->>'batter_base'='2') as doubles,
      count(*) filter(where (event_type='HIT' or (event_type='COMPOUND_OUT' and event_data->>'play_kind'='MIXED_BATTED')) and event_data->>'batter_base'='3') as triples,
      count(*) filter(where (event_type='HIT' or (event_type='COMPOUND_OUT' and event_data->>'play_kind'='MIXED_BATTED')) and event_data->>'batter_base'='4') as hr,
      case when count(*) filter (where credit.rbi is null and event_type in
          ('HIT','BALL','SACRIFICE_FLY','COMPOUND_OUT')) = 0
        then coalesce(sum(credit.rbi),0)::bigint end as rbi,
      count(*) filter(where event_type='BALL' and event_data->>'plate_appearance_completed'='true') as bb,
      count(*) filter(where event_type='STRIKE' and event_data->>'plate_appearance_completed'='true') as k,
      count(*) filter(where event_type='SACRIFICE_FLY' or (event_type='COMPOUND_OUT' and event_data->>'sf'='1')) as sf
    from active_events e
    join public.players p on p.id::text=e.event_data->>'batter_id'
    cross join lateral (
      select coalesce(
        case when jsonb_typeof(e.event_data->'rbi')='number'
          and e.event_data->>'rbi' ~ '^[0-4]$' then (e.event_data->>'rbi')::int end,
        case when jsonb_typeof(e.event_data->'rbis')='number'
          and e.event_data->>'rbis' ~ '^[0-4]$' then (e.event_data->>'rbis')::int end,
        case when e.event_data->>'runs'='0' then 0 end
      ) as rbi
    ) credit
    where (p_player is null or p.id=p_player)
      and (event_type in ('HIT','ERROR','DOUBLE_PLAY','OUT','SACRIFICE_FLY','COMPOUND_OUT')
        or (event_type in ('STRIKE','BALL') and event_data->>'plate_appearance_completed'='true'))
    group by p.id,e.batting_team_id
  ), runs_by_player as (
    select p.id as player_id,e.batting_team_id as team_id,count(*) as runs
    from active_events e
    cross join lateral (
      select distinct value as player_id
      from jsonb_array_elements_text(case
        when jsonb_typeof(e.event_data->'scoring_player_ids')='array'
          then e.event_data->'scoring_player_ids'
        else '[]'::jsonb end)
    ) scorer
    join public.players p on p.id::text=scorer.player_id
    where e.event_type in ('HIT','ERROR','BALL','RUNNER_MOVE','SACRIFICE_FLY','COMPOUND_OUT')
    group by p.id,e.batting_team_id
  ), team_totals as (
    select team_id,sum(runs) as attributed_runs from runs_by_player group by team_id
  )
  select coalesce(b.player_id,r.player_id),coalesce(b.team_id,r.team_id),
    coalesce(b.ab,0),coalesce(b.h,0),coalesce(b.doubles,0),coalesce(b.triples,0),
    coalesce(b.hr,0),case when b.player_id is null then 0 else b.rbi end,coalesce(b.bb,0),coalesce(b.k,0),coalesce(b.sf,0),
    case when coalesce(t.attributed_runs,0) =
      case when coalesce(b.team_id,r.team_id)=g.home_team_id then g.home_runs else g.away_runs end
      then coalesce(r.runs,0) end
  from batting b full join runs_by_player r using (player_id,team_id)
  cross join official_game g
  left join team_totals t on t.team_id=coalesce(b.team_id,r.team_id)
  where p_player is null or coalesce(b.player_id,r.player_id)=p_player;
$function$$pf104_new$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '21783e6fcf69761d8e7c5210fd190159'
 OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target)
 THEN RAISE EXCEPTION 'PF104_FUNCTION_METADATA_DRIFT %',target; END IF;
END $pf104_patch$;

DO $pf104_patch$
DECLARE target regprocedure := 'public.swl_v59_spectator_box_source(uuid)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM 'c3a2cab52213a5c0c42a1743b1b873a6'
 THEN RAISE EXCEPTION 'PF104_FUNCTION_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf104_new$CREATE OR REPLACE FUNCTION public.swl_v59_spectator_box_source(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  WITH lineups AS (
    SELECT jsonb_build_object('team_id', l.team_id, 'pitcher_id', l.pitcher_id,
      'defensive_positions', l.defensive_positions,
      'designated_hitter_id', l.designated_hitter_id,
      'lineup', (SELECT coalesce(jsonb_agg(jsonb_build_object(
        'player_id',s.slot->'player_id','order',s.slot->'order',
        'batting_order',s.slot->'batting_order','batting_role',s.slot->'batting_role')
        ORDER BY s.ord),'[]'::jsonb)
        FROM jsonb_array_elements(l.lineup) WITH ORDINALITY AS s(slot,ord))) AS data, l.team_id
    FROM public.swl_game_lineups l WHERE l.game_id=p_game_id
  ), events AS (
    SELECT e.id, e.version, jsonb_build_object('version', e.version,
             'inning', e.inning,
             'is_top', e.is_top,
             'batting_team_id', e.batting_team_id,
             'event_type', e.event_type,
       'event_data', (SELECT coalesce(jsonb_object_agg(f.key,f.value),'{}'::jsonb)
         FROM jsonb_each(CASE WHEN jsonb_typeof(e.event_data)='object'
              THEN e.event_data ELSE '{}'::jsonb END) f
         WHERE f.key IN ('advance_cause', 'source', 'destination', 'advances', 'first_to', 'second_to', 'third_to', 'batter_base', 'batter_id', 'incoming_player_id', 'outgoing_player_id', 'out_runner_id', 'out_runner_ids', 'outs', 'outs_added', 'pitcher_id', 'plate_appearance_completed', 'player_id', 'rbi', 'reverts_version', 'swl_fielding_route', 'runner_id', 'runs', 'scope', 'scoring_player_ids','play_kind','retirements','safe_destinations','runs_before_final_out','last_out_player_id','ab','sf','compound_undo_available','errors_added','rbi_sources','error_only_run_sources')) || jsonb_build_object('fielding_credits',swl_private.v59_visible_fielding(e.id,e.game_id))) AS data
    FROM public.swl_game_events e WHERE e.game_id=p_game_id
  ), changes AS (
    SELECT c.version, c.team_id, jsonb_build_object('version', c.version,
             'team_id', c.team_id,
             'old_pitcher_id', c.old_pitcher_id,
             'new_pitcher_id', c.new_pitcher_id) AS data
    FROM public.swl_v56_pitcher_changes c WHERE c.game_id=p_game_id
  ), pitches AS (
    SELECT p.version, p.pitcher_id, jsonb_build_object('version', p.version,
             'pitcher_id', p.pitcher_id,
             'outs', p.outs,
             'hits', p.hits,
             'walks', p.walks,
             'strikes_out', p.strikes_out,
             'pitch_count', to_jsonb(p)->'pitch_count',
             'pitch_balls', to_jsonb(p)->'pitch_balls',
             'pitch_strikes', to_jsonb(p)->'pitch_strikes',
             'pitch_in_play', to_jsonb(p)->'pitch_in_play') AS data
    FROM public.swl_v56_pitching_events p WHERE p.game_id=p_game_id
  ), player_ids AS (
    SELECT slot->>'player_id' AS id
      FROM lineups l CROSS JOIN LATERAL jsonb_array_elements(l.data->'lineup') AS slot
    UNION SELECT jsonb_object_keys(CASE
      WHEN jsonb_typeof(data->'defensive_positions')='object'
        THEN data->'defensive_positions' ELSE '{}'::jsonb END) FROM lineups
    UNION SELECT data->>'designated_hitter_id' FROM lineups
    UNION SELECT data->>'pitcher_id' FROM lineups
    UNION SELECT data->>'old_pitcher_id' FROM changes
    UNION SELECT data->>'new_pitcher_id' FROM changes
    UNION SELECT pitcher_id::text FROM pitches
    UNION SELECT data->'event_data'->>'batter_id' FROM events
    UNION SELECT data->'event_data'->>'incoming_player_id' FROM events
    UNION SELECT data->'event_data'->>'outgoing_player_id' FROM events
    UNION SELECT credit->>'player_id' FROM events e CROSS JOIN LATERAL jsonb_array_elements(
      CASE WHEN jsonb_typeof(e.data->'event_data'->'fielding_credits')='array'
        THEN e.data->'event_data'->'fielding_credits' ELSE '[]'::jsonb END) AS credit
    UNION SELECT scorer FROM events e CROSS JOIN LATERAL jsonb_array_elements_text(
      CASE WHEN jsonb_typeof(e.data->'event_data'->'scoring_player_ids')='array'
        THEN e.data->'event_data'->'scoring_player_ids' ELSE '[]'::jsonb END) AS scorer
  )
  SELECT jsonb_build_object(
    'game', jsonb_build_object('id', g.id,
             'game_pin', g.game_pin,
             'status', g.status,
             'created_at', g.created_at,
             'version', g.version,
             'inning', g.inning,
             'is_top', g.is_top,
             'swl_finish_reason', g.swl_finish_reason,
             'swl_regulation_innings', g.swl_regulation_innings,
             'swl_cl_capture_enabled', g.swl_cl_capture_enabled,
             'home_team_id', g.home_team_id,
             'away_team_id', g.away_team_id,
             'home_runs', g.home_runs,
             'away_runs', g.away_runs,
             'home_hits', g.home_hits,
             'away_hits', g.away_hits,
             'home_errors', g.home_errors,
             'away_errors', g.away_errors,
             'home_innings', g.home_innings,
             'away_innings', g.away_innings),
    'lineups', (SELECT coalesce(jsonb_agg(l.data ORDER BY l.team_id),'[]'::jsonb) FROM lineups l),
    'events', (SELECT coalesce(jsonb_agg(e.data ORDER BY e.version,e.id),'[]'::jsonb)
               FROM events e WHERE e.version<=g.version),
    'changes', (SELECT coalesce(jsonb_agg(c.data ORDER BY c.version,c.team_id),'[]'::jsonb)
                FROM changes c WHERE c.version<=g.version),
    'pitches', (SELECT coalesce(jsonb_agg(p.data ORDER BY p.version,p.pitcher_id),'[]'::jsonb)
                FROM pitches p WHERE p.version<=g.version),
    'players', (SELECT coalesce(jsonb_agg(jsonb_build_object('id',p.id,
      'first_name',CASE WHEN swl_private.v59_fan_can_list(p.id) THEN p.first_name END,
      'last_name',CASE WHEN swl_private.v59_fan_can_list(p.id) THEN p.last_name END,
      'jersey_number',p.jersey_number) ORDER BY p.id),'[]'::jsonb)
      FROM player_ids i JOIN public.players p ON p.id=CASE
        WHEN i.id ~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN i.id::uuid END)
  )
  FROM public.swl_live_games g
  WHERE g.id=p_game_id AND (SELECT auth.uid()) IS NOT NULL
    AND g.status IN ('IN_PROGRESS','FINAL','OFFICIAL');
$function$$pf104_new$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM 'f0194e0a686df224d7efee317f0deb56'
 OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target)
 THEN RAISE EXCEPTION 'PF104_FUNCTION_METADATA_DRIFT %',target; END IF;
END $pf104_patch$;

DO $pf104_patch$
DECLARE target regprocedure := 'public.swl_v57_spectator_box_source(uuid)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '4dc179aa278a67bbe65c521a64167794'
 THEN RAISE EXCEPTION 'PF104_FUNCTION_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf104_new$CREATE OR REPLACE FUNCTION public.swl_v57_spectator_box_source(p_game_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  WITH lineups AS (
    SELECT jsonb_build_object('team_id', l.team_id, 'pitcher_id', l.pitcher_id,
      'defensive_positions', l.defensive_positions,
      'designated_hitter_id', l.designated_hitter_id,
      'lineup', (SELECT coalesce(jsonb_agg(jsonb_build_object(
        'player_id',s.slot->'player_id','order',s.slot->'order',
        'batting_order',s.slot->'batting_order','batting_role',s.slot->'batting_role')
        ORDER BY s.ord),'[]'::jsonb)
        FROM jsonb_array_elements(l.lineup) WITH ORDINALITY AS s(slot,ord))) AS data, l.team_id
    FROM public.swl_game_lineups l WHERE l.game_id=p_game_id
  ), events AS (
    SELECT e.id, e.version, jsonb_build_object('version', e.version,
             'inning', e.inning,
             'is_top', e.is_top,
             'batting_team_id', e.batting_team_id,
             'event_type', e.event_type,
       'event_data', (SELECT coalesce(jsonb_object_agg(f.key,f.value),'{}'::jsonb)
         FROM jsonb_each(CASE WHEN jsonb_typeof(e.event_data)='object'
              THEN e.event_data ELSE '{}'::jsonb END) f
         WHERE f.key IN ('advance_cause', 'source', 'destination', 'advances', 'first_to', 'second_to', 'third_to', 'batter_base', 'batter_id', 'incoming_player_id', 'outgoing_player_id', 'out_runner_id', 'out_runner_ids', 'outs', 'outs_added', 'pitcher_id', 'plate_appearance_completed', 'player_id', 'rbi', 'reverts_version', 'runner_id', 'runs', 'scope', 'scoring_player_ids','play_kind','retirements','safe_destinations','runs_before_final_out','last_out_player_id','ab','sf','compound_undo_available','errors_added','rbi_sources','error_only_run_sources'))) AS data
    FROM public.swl_game_events e WHERE e.game_id=p_game_id
  ), changes AS (
    SELECT c.version, c.team_id, jsonb_build_object('version', c.version,
             'team_id', c.team_id,
             'old_pitcher_id', c.old_pitcher_id,
             'new_pitcher_id', c.new_pitcher_id) AS data
    FROM public.swl_v56_pitcher_changes c WHERE c.game_id=p_game_id
  ), pitches AS (
    SELECT p.version, p.pitcher_id, jsonb_build_object('version', p.version,
             'pitcher_id', p.pitcher_id,
             'outs', p.outs,
             'hits', p.hits,
             'walks', p.walks,
             'strikes_out', p.strikes_out,
             'pitch_count', to_jsonb(p)->'pitch_count',
             'pitch_balls', to_jsonb(p)->'pitch_balls',
             'pitch_strikes', to_jsonb(p)->'pitch_strikes',
             'pitch_in_play', to_jsonb(p)->'pitch_in_play') AS data
    FROM public.swl_v56_pitching_events p WHERE p.game_id=p_game_id
  ), player_ids AS (
    SELECT slot->>'player_id' AS id
      FROM lineups l CROSS JOIN LATERAL jsonb_array_elements(l.data->'lineup') AS slot
    UNION SELECT jsonb_object_keys(CASE
      WHEN jsonb_typeof(data->'defensive_positions')='object'
        THEN data->'defensive_positions' ELSE '{}'::jsonb END) FROM lineups
    UNION SELECT data->>'designated_hitter_id' FROM lineups
    UNION SELECT data->>'pitcher_id' FROM lineups
    UNION SELECT data->>'old_pitcher_id' FROM changes
    UNION SELECT data->>'new_pitcher_id' FROM changes
    UNION SELECT pitcher_id::text FROM pitches
    UNION SELECT data->'event_data'->>'batter_id' FROM events
    UNION SELECT data->'event_data'->>'incoming_player_id' FROM events
    UNION SELECT data->'event_data'->>'outgoing_player_id' FROM events
    UNION SELECT scorer FROM events e CROSS JOIN LATERAL jsonb_array_elements_text(
      CASE WHEN jsonb_typeof(e.data->'event_data'->'scoring_player_ids')='array'
        THEN e.data->'event_data'->'scoring_player_ids' ELSE '[]'::jsonb END) AS scorer
  )
  SELECT jsonb_build_object(
    'game', jsonb_build_object('id', g.id,
             'game_pin', g.game_pin,
             'status', g.status,
             'created_at', g.created_at,
             'version', g.version,
             'inning', g.inning,
             'is_top', g.is_top,
             'swl_finish_reason', g.swl_finish_reason,
             'swl_regulation_innings', g.swl_regulation_innings,
             'swl_cl_capture_enabled', g.swl_cl_capture_enabled,
             'home_team_id', g.home_team_id,
             'away_team_id', g.away_team_id,
             'home_runs', g.home_runs,
             'away_runs', g.away_runs,
             'home_hits', g.home_hits,
             'away_hits', g.away_hits,
             'home_errors', g.home_errors,
             'away_errors', g.away_errors,
             'home_innings', g.home_innings,
             'away_innings', g.away_innings),
    'lineups', (SELECT coalesce(jsonb_agg(l.data ORDER BY l.team_id),'[]'::jsonb) FROM lineups l),
    'events', (SELECT coalesce(jsonb_agg(e.data ORDER BY e.version,e.id),'[]'::jsonb)
               FROM events e WHERE e.version<=g.version),
    'changes', (SELECT coalesce(jsonb_agg(c.data ORDER BY c.version,c.team_id),'[]'::jsonb)
                FROM changes c WHERE c.version<=g.version),
    'pitches', (SELECT coalesce(jsonb_agg(p.data ORDER BY p.version,p.pitcher_id),'[]'::jsonb)
                FROM pitches p WHERE p.version<=g.version),
    'players', (SELECT coalesce(jsonb_agg(jsonb_build_object('id',p.id,
      'first_name',p.first_name,'last_name',p.last_name,'jersey_number',p.jersey_number) ORDER BY p.id),'[]'::jsonb)
      FROM player_ids i JOIN public.players p ON p.id=CASE
        WHEN i.id ~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN i.id::uuid END)
  )
  FROM public.swl_live_games g
  WHERE g.id=p_game_id AND (SELECT auth.uid()) IS NOT NULL
    AND g.status IN ('IN_PROGRESS','FINAL','OFFICIAL');
$function$$pf104_new$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '6a872e521f48bdb6e7e3ef81b2745049'
 OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target)
 THEN RAISE EXCEPTION 'PF104_FUNCTION_METADATA_DRIFT %',target; END IF;
END $pf104_patch$;

DO $pf104_patch$
DECLARE target regprocedure := 'public.swl_v56_special_play(uuid,bigint,text,uuid,jsonb)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM 'ac12d994455eb7db0a2e7996735e87d9'
 THEN RAISE EXCEPTION 'PF104_FUNCTION_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf104_new$CREATE OR REPLACE FUNCTION public.swl_v56_special_play(p_game_id uuid, p_expected_version bigint, p_action text, p_batter_id uuid, p_data jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  g public.swl_live_games%rowtype;
  team uuid;
  pitcher uuid;
  runner uuid;
  runner_text text;
  ghost uuid;
  players uuid[];
  moved uuid[] := array[null,null,null]::uuid[];
  keys text[] := array['first','second','third'];
  occupied boolean[];
  resulting boolean[];
  source int;
  dest int;
  destinations int[];
  runs int := 0;
  scoring_players uuid[] := ARRAY[]::uuid[];
  made int := 0;
  previous_dest int := 0;
  next_dest int;
  terminal boolean;
  plate boolean;
  batting_order jsonb;
  turn_order integer;
  lineup_revision bigint;
  details jsonb;
begin
  -- Rechazar solicitudes no autenticadas antes de interpretar datos externos.
  if auth.uid() is null then
    raise exception 'AUTH_REQUIRED' using errcode = '42501';
  end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then
    raise exception 'Los datos de la jugada deben ser un objeto JSON.';
  end if;
  -- Evitar operaciones con bateador ausente o avances ambiguos.
  if p_action in ('DOUBLE_PLAY','SACRIFICE_FLY') and p_batter_id is null then
    raise exception 'La jugada requiere un bateador identificado.';
  end if;
  if p_action in ('RUNNER_MOVE','RUNNER_OUT','DOUBLE_PLAY','RUNNER_REPLACE')
      and (p_data ->> 'source') is null then
    raise exception 'La jugada requiere base de origen.';
  end if;
  -- Convertir los parámetros solo después de verificar el objeto JSON.
  -- Así los errores de tipo son explícitos y no fallan durante DECLARE.
  -- Validar TODOS los destinos antes de convertirlos a integer.
  -- JSON permite decimales, exponentes y cadenas arbitrarias; la RPC solo
  -- admite enteros de base (0 = home, 1..3 = bases). null es opcional.
  if exists (
    select 1 from jsonb_each(p_data) as field(key, value)
    where field.key = any(array['source','destination','first_to','second_to','third_to'])
      and field.value <> 'null'::jsonb
      and (
        jsonb_typeof(field.value) <> 'number'
        or field.value::text !~ '^[0-3]$'
      )
  ) then
    raise exception 'Las bases y destinos deben ser enteros entre 0 y 3.';
  end if;
  -- El jugador puede ser UUID o el marcador especial LAST_OUT solo para extras.
  -- Validar el texto antes de convertirlo a uuid (evita mensajes crípticos).
  if p_action in ('GHOST_RUNNER','RUNNER_REPLACE') then
    if jsonb_typeof(p_data -> 'player_id') <> 'string'
       or (p_data ->> 'player_id') is null
       or not (
         (p_action = 'GHOST_RUNNER' and btrim(p_data ->> 'player_id') = 'LAST_OUT')
         or (p_data ->> 'player_id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
       ) then
      raise exception 'Seleccione un jugador válido para esta jugada.';
    end if;
  end if;
  source := (p_data ->> 'source')::integer;
  dest := (p_data ->> 'destination')::integer;
  destinations := array[(p_data ->> 'first_to')::integer,
    (p_data ->> 'second_to')::integer,(p_data ->> 'third_to')::integer];
  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  IF p_action IN ('RUNNER_OUT','SACRIFICE_FLY') AND g.outs=2 THEN
    PERFORM swl_private.pf89_capture(g);
  END IF;
  if g.inning is null or g.inning < 1
      or g.outs is null or g.outs not between 0 and 2
      or g.balls is null or g.balls not between 0 and 3
      or g.strikes is null or g.strikes not between 0 and 2
      or g.home_runs is null or g.home_runs < 0
      or g.away_runs is null or g.away_runs < 0 then
    raise exception 'Estado de partido inválido para una jugada especial.';
  end if;
  team := case when g.is_top then g.away_team_id else g.home_team_id end;
  if p_action is null or p_action not in ('RUNNER_MOVE','RUNNER_OUT','RUNNER_REPLACE','GHOST_RUNNER','DOUBLE_PLAY','SACRIFICE_FLY') then
    raise exception 'Jugada especial inválida.';
  end if;
  -- No interpretar un JSON incompleto o nulo como bases vacías.
  if g.bases_state is null or jsonb_typeof(g.bases_state) <> 'object' then
    raise exception 'El estado de bases está incompleto o es inválido.';
  end if;
  if not (g.bases_state ?& array['first','second','third'])
      or (select count(*) from jsonb_object_keys(g.bases_state)) <> 3 then
    raise exception 'El estado de bases está incompleto o es inválido.';
  end if;
  if exists (select 1 from jsonb_each(g.bases_state) e
      where not (e.key = any(keys)) or jsonb_typeof(e.value) <> 'boolean') then
    raise exception 'El formato de bases instalado requiere revisar el adaptador.';
  end if;
  occupied := array[coalesce(g.bases_state -> 'first' = 'true'::jsonb,false),
    coalesce(g.bases_state -> 'second' = 'true'::jsonb,false),
    coalesce(g.bases_state -> 'third' = 'true'::jsonb,false)];
  resulting := occupied;
  players := g.swl_base_players;
  perform public.swl_v56_validate_base_players(occupied,players);
  ghost := g.swl_ghost_player;
  plate := p_action in ('SACRIFICE_FLY','DOUBLE_PLAY');
  if plate then
    if p_batter_id = any(players) then
      raise exception 'El bateador ya figura como corredor.';
    end if;
    select lineup into strict batting_order from public.swl_game_lineups
      where game_id = g.id and team_id = team;
    select next_order into turn_order from public.swl_game_batting_turns
      where game_id = g.id and team_id = team;
    turn_order := coalesce(turn_order,1);
    if p_batter_id is null or not exists (
        select 1 from jsonb_array_elements(batting_order) as slot(item)
        where coalesce(slot.item ->> 'order', slot.item ->> 'batting_order') = turn_order::text
          and slot.item ->> 'player_id' = p_batter_id::text) then
      raise exception 'El bateador cambió.';
    end if;
  end if;
  if p_action = 'RUNNER_REPLACE' then
    if source is null or source not between 1 and 3 or not occupied[source] or players[source] is null then
      raise exception 'Falta la identidad confirmada del corredor.';
    end if;
    -- El identificador del sustituto proviene del cliente: validar antes del cast.
    -- No aceptar LAST_OUT en sustituciones; es exclusivo del corredor fantasma.
    runner_text := p_data ->> 'player_id';
    if runner_text is null or runner_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'Seleccione un jugador sustituto con identificador válido.';
    end if;
    runner := runner_text::uuid;
    if runner = any(players) then raise exception 'El sustituto ya ocupa una base.'; end if;
    select lineup, revision into strict batting_order, lineup_revision from public.swl_game_lineups
      where game_id = g.id and team_id = team;
    select coalesce(slot.item ->> 'order', slot.item ->> 'batting_order')::integer into turn_order
      from jsonb_array_elements(batting_order) as slot(item)
      where slot.item ->> 'player_id' = players[source]::text;
    if turn_order is null then raise exception 'El corredor no pertenece al turno activo.'; end if;
    if exists (select 1 from public.swl_game_lineups l
        where l.game_id = g.id and l.team_id = team and l.pitcher_id is not null) then
      perform public.swl_v56_substitute_batter(g.id,team,turn_order,players[source],runner,lineup_revision,g.version);
    else
      perform public.swl_v53_substitute_batter(g.id,team,turn_order,players[source],runner,lineup_revision,g.version);
    end if;
    update public.swl_live_games set swl_base_players = array_replace(swl_base_players, players[source], runner),
      swl_ghost_player = case when swl_ghost_player = players[source] then runner else swl_ghost_player end
      where id = g.id;
    return;
  end if;
  if p_action in ('RUNNER_MOVE','RUNNER_OUT','DOUBLE_PLAY') then
    if source is null or source not between 1 and 3 or not occupied[source] then
      raise exception 'No hay corredor en la base de origen.';
    end if;
    runner := players[source];
    if runner is null and p_action in ('RUNNER_MOVE','RUNNER_OUT','DOUBLE_PLAY') then
      raise exception 'Confirme la identidad del corredor antes de registrar la jugada.';
    end if;
    if p_action = 'RUNNER_MOVE' then
      if dest is null or dest not between 0 and 3 or source = dest or (dest <> 0 and dest < source) then raise exception 'Destino inválido: no se permite retroceder de base.'; end if;
      next_dest := case when dest = 0 then 4 else dest end;
      for i in least(source,next_dest)..least(3,greatest(source,next_dest)) loop
        if i <> source and occupied[i] then raise exception 'Hay un corredor en el trayecto.'; end if;
      end loop;
      if dest = 0 then
        runs := 1;
        scoring_players := array_append(scoring_players, runner);
      else
        if resulting[dest] then
          raise exception 'La base de destino ya está ocupada.';
        end if;
        resulting[dest] := true;
        players[dest] := runner;
      end if;
    else
      -- RUNNER_OUT: destination=0 identifica out en home, nunca carrera.
      -- Para otros outs, destination identifica la base donde ocurrió.
      if p_action = 'RUNNER_OUT' and (dest is null or dest not between 0 and 3
          or (dest > 0 and dest < source)) then
        raise exception 'Indique la base del out (0 = home); no se permite retroceder.';
      end if;
      -- DOUBLE_PLAY registra el out del bateador y el de un corredor existente.
      -- No se suman carreras por esta acción.
      made := case when p_action = 'DOUBLE_PLAY' then 2 else 1 end;
    end if;
    resulting[source] := false;
    players[source] := null;
  elsif p_action = 'SACRIFICE_FLY' then
    if g.outs >= 2 or not occupied[3] or players[3] is null
       or destinations[3] is distinct from 0 then
      raise exception 'El sacrificio requiere carrera desde tercera y menos de dos outs.';
    end if;
    resulting := array[false,false,false];
    -- Procesar desde tercera hacia primera. El corredor adelantado debe
    -- terminar por delante del que viene detras; home se representa como 4.
    previous_dest := 4;
    for i in reverse 3..1 loop
      dest := destinations[i];
      if occupied[i] is distinct from (dest is not null)
          or (dest is not null and (dest < 0 or dest > 3 or (dest > 0 and dest < i))) then
        raise exception 'Avance invalido.';
      end if;
      if occupied[i] then
        next_dest := case when dest = 0 then 4 else dest end;
        if next_dest > previous_dest or (next_dest = previous_dest and next_dest <> 4) then
          raise exception 'Los corredores no pueden rebasarse ni ocupar la misma base.';
        end if;
        previous_dest := next_dest;
        if dest = 0 then
          runs := runs + 1;
          scoring_players := array_append(scoring_players, players[i]);
        else
          resulting[dest] := true;
          moved[dest] := players[i];
        end if;
      end if;
    end loop;
    players := moved;
    made := 1;
  elsif p_action = 'GHOST_RUNNER' then
    if g.swl_regulation_innings is null or g.swl_regulation_innings < 1
       or g.swl_allow_roster_ghost is null
       or g.inning <= g.swl_regulation_innings
       or occupied[1] or occupied[2] or occupied[3]
       or g.outs <> 0 or g.balls <> 0 or g.strikes <> 0 then
      raise exception 'El corredor fantasma requiere el inicio de una media entrada extra y bases vacías.';
    end if;
    if exists (select 1 from public.swl_game_events where game_id = g.id and inning = g.inning
      and is_top = g.is_top) then
      raise exception 'Ya se colocó un corredor fantasma en esta media entrada.';
    end if;
    if btrim(p_data ->> 'player_id') = 'LAST_OUT' then
      -- Leer primero como texto: un evento histórico incompleto no debe
      -- provocar una excepción de conversión a UUID.
      select case when event_type::text in ('RUNNER_OUT','DOUBLE_PLAY','HIT')
          then coalesce(nullif(btrim(event_data ->> 'last_out_player_id'), ''),
                        nullif(btrim(event_data ->> 'runner_id'), ''),
                        nullif(btrim(event_data ->> 'out_runner_id'), ''))
          else coalesce(nullif(btrim(event_data ->> 'last_out_player_id'), ''),
                        nullif(btrim(event_data ->> 'batter_id'), '')) end
        into runner_text
        from public.swl_game_events
        where game_id = g.id and batting_team_id = team and
          (event_type::text in ('OUT','RUNNER_OUT','SACRIFICE_FLY','DOUBLE_PLAY','COMPOUND_OUT')
           or (event_type::text = 'HIT' and event_data -> 'third_out' = 'true'::jsonb)
           or (event_type::text = 'STRIKE'
               and event_data -> 'plate_appearance_completed' = 'true'::jsonb))
        AND (event_type::text <> 'COMPOUND_OUT' OR (coalesce(event_data->>'outs_added','0') <> '0' AND NOT EXISTS (
          SELECT 1 FROM public.swl_game_events u WHERE u.game_id=g.id AND u.event_type='UNDO_OUT'
            AND u.version<=g.version AND u.event_data->>'reverts_version'=swl_game_events.version::text)))
        order by version desc nulls last, id desc limit 1;
      -- Normalizar también el valor seleccionado del historial: el cast y
      -- la expresión regular deben comprobar exactamente el mismo texto.
      runner_text := nullif(btrim(runner_text), '');
      if runner_text is null
         or runner_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
        raise exception 'No se pudo identificar al jugador del último out. Seleccione un corredor del roster.';
      end if;
      runner := runner_text::uuid;
    else
      runner := (p_data ->> 'player_id')::uuid;
    end if;
    if not g.swl_allow_roster_ghost and not exists (
        select 1 from public.swl_game_lineups l, jsonb_array_elements(l.lineup) slot
        where l.game_id = g.id and l.team_id = team and slot ->> 'player_id' = runner::text) then
      raise exception 'Este torneo requiere un jugador del lineup activo.';
    end if;
    if runner is null or runner = any(players) or
        (occupied[1] and players[1] is null) or (occupied[3] and players[3] is null)
        or not exists (select 1 from public.rosters r where r.team_id = team
          and r.player_id = runner and r.removed_at is null) then
      raise exception 'Identidad del corredor no elegible o no confirmada.';
    end if;
    resulting[2] := true;
    players[2] := runner;
    ghost := runner;
  else
    raise exception 'Acción especial sin rama de procesamiento: %', p_action;
  end if;
  -- No permitir un doble play que intente producir un cuarto out.
  if p_action = 'DOUBLE_PLAY' and g.outs > 1 then
    raise exception 'No se puede registrar doble play con dos outs.';
  end if;
  if p_action in ('RUNNER_OUT','DOUBLE_PLAY') and runner is null then
    raise exception 'Se requiere identificar al corredor retirado en la doble matanza.';
  end if;
  -- En una doble matanza el bateador y el corredor son dos outs distintos.
  -- No permitir que el mismo pelotero figure en ambos roles.
  if p_action = 'DOUBLE_PLAY' and runner = p_batter_id then
    raise exception 'El bateador y el corredor retirado deben ser distintos.';
  end if;
  if g.outs+made > 3 then raise exception 'La jugada supera los tres outs.'; end if;
  terminal := g.outs+made = 3;
  perform public.swl_v56_validate_base_players(resulting,players);
  update public.swl_live_games set version = g.version+1, updated_at = now(),
    outs = case when terminal then 0 else g.outs+made end,
    inning = g.inning + case when terminal and not g.is_top then 1 else 0 end,
    is_top = case when terminal then not g.is_top else g.is_top end,
    balls = case when plate or terminal then 0 else g.balls end,
    strikes = case when plate or terminal then 0 else g.strikes end,
    away_runs = g.away_runs + case when g.is_top then runs else 0 end,
    home_runs = g.home_runs + case when g.is_top then 0 else runs end,
    away_innings = case when g.is_top then public.swl_v56_add_inning_runs(g.away_innings,g.inning,runs) else g.away_innings end,
    home_innings = case when not g.is_top then public.swl_v56_add_inning_runs(g.home_innings,g.inning,runs) else g.home_innings end,
    bases_state = jsonb_build_object('first',not terminal and resulting[1],
      'second',not terminal and resulting[2],'third',not terminal and resulting[3]),
    swl_base_players = case when terminal then array[null,null,null]::uuid[] else players end,
    swl_ghost_player = case when not terminal and ghost = any(players) then ghost end
    where id = g.id;
  if plate then
    insert into public.swl_game_batting_turns(game_id,team_id,next_order)
      values(g.id,team,turn_order % jsonb_array_length(batting_order)+1)
      on conflict (game_id,team_id) do update set next_order = excluded.next_order;
  end if;
  details := p_data || jsonb_build_object('plate_appearance_completed',plate,'batter_id',p_batter_id,
    'runner_id',runner, 'runs',runs, 'scoring_player_ids',to_jsonb(scoring_players), 'outs',made,'sf',case when p_action = 'SACRIFICE_FLY' then 1 else 0 end,
    'ab',case when p_action = 'DOUBLE_PLAY' then 1 else 0 end,
    'rbi',case when p_action = 'SACRIFICE_FLY' then runs else 0 end,
    'last_out_player_id', case when p_action in ('RUNNER_OUT','DOUBLE_PLAY') then runner
      when p_action = 'SACRIFICE_FLY' then p_batter_id end);
  insert into public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
    values(g.id,auth.uid(),team,g.inning,g.is_top,p_action,details,g.version+1);
  select pitcher_id into pitcher from public.swl_game_lineups where game_id = g.id
    and team_id = (case when g.is_top then g.home_team_id else g.away_team_id end);
  perform public.swl_v56_accumulate_pitching(g,pitcher,p_action);
  perform public.swl_v56_close_after_play(g);
end;
$function$$pf104_new$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '8be9885f3678480cdd26044451902607'
 OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target)
 THEN RAISE EXCEPTION 'PF104_FUNCTION_METADATA_DRIFT %',target; END IF;
END $pf104_patch$;

COMMIT;
