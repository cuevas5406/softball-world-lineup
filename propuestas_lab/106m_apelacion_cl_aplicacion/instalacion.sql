-- PF106-M application: candidate only; no execution without explicit authorization.
BEGIN;
SET LOCAL lock_timeout='5s';
LOCK TABLE public.swl_live_games, public.swl_game_events IN ACCESS EXCLUSIVE MODE;
DO $deps$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('swl_private.pf106l_plan_retained_clean(uuid,bigint,integer,integer,text,boolean)')) IS DISTINCT FROM '2934ff34c0c6398c988b59bf83d86809'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('swl_private.pf106_undo_fourth_out(uuid,bigint)')) IS DISTINCT FROM 'f8cca1e4821433c12724c600d667d538'
 THEN RAISE EXCEPTION 'PF106M_DEPENDENCY_DRIFT'; END IF;
END $deps$;
DO $patch$
DECLARE target regprocedure := 'swl_private.pf106_apply_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '3a9919236d8215cb002b046994897ab9' THEN RAISE EXCEPTION 'PF106M_DEPENDENCY_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf106m_def$CREATE OR REPLACE FUNCTION swl_private.pf106_apply_fourth_out(
 p_game_id uuid,p_expected_version bigint,p_source integer,p_base integer,
 p_kind text,p_window_confirmed boolean,p_review_unchanged boolean)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE
 g public.swl_live_games%ROWTYPE; e public.swl_game_events%ROWTYPE; b swl_private.pf103_before%ROWTYPE;
 prior public.swl_live_games%ROWTYPE; actor uuid:=auth.uid(); plan jsonb; revised jsonb;
 before_score jsonb; after_score jsonb; actual_score jsonb; runs integer; rbi integer; removed jsonb; name text; filtered jsonb; cl_plan jsonb; cl_marker jsonb:='{}'::jsonb; half_runs integer;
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
   IF prior.inning NOT BETWEEN 1 AND 100 OR prior.is_top IS NULL THEN RAISE EXCEPTION 'PF106B_CL_REVIEW_REQUIRED'; END IF;
   half_runs:=coalesce(((CASE WHEN prior.is_top THEN prior.away_innings ELSE prior.home_innings END)->>(prior.inning-1))::int,0)
     +(e.event_data->>'runs')::int+(plan->>'runs_delta')::int;
   IF half_runs=0 THEN
     PERFORM swl_private.pf106j_assert_zero_half(prior,(e.event_data->>'runs')::int+(plan->>'runs_delta')::int);
     cl_marker:=jsonb_build_object('appeal_cl_scope','ZERO_HALF');
   ELSE
     cl_plan:=swl_private.pf106l_plan_retained_clean(g.id,g.version,p_source,p_base,p_kind,p_window_confirmed);
     IF cl_plan->'appeal_plan' IS DISTINCT FROM plan OR cl_plan->'apply_allowed' IS DISTINCT FROM 'false'::jsonb
       OR cl_plan->>'scope' IS DISTINCT FROM 'RETAINED_CLEAN_HALF'
       OR cl_plan->'retained_runs' IS DISTINCT FROM to_jsonb(half_runs)
       OR cl_plan->'original_version' IS DISTINCT FROM to_jsonb(e.version)
       OR cl_plan->'game_id' IS DISTINCT FROM to_jsonb(g.id)
       OR cl_plan->'inning' IS DISTINCT FROM to_jsonb(e.inning) OR cl_plan->'is_top' IS DISTINCT FROM to_jsonb(e.is_top)
     THEN RAISE EXCEPTION 'PF106M_PLAN_DRIFT'; END IF;
     -- Only already-visible scoring UUIDs and pitching UUIDs; no private plan, actor or snapshot.
     cl_marker:=jsonb_build_object('appeal_cl_scope','RETAINED_CLEAN_HALF',
        'appeal_cl_review',cl_plan-'appeal_plan'-'game_id'-'apply_allowed');
   END IF;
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
   'score_overlay',revised,'removed_scorer_ids',plan->'removed_scorer_ids') || cl_marker,g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','BASE_APPEAL','appeal_original_version',e.version,'score',after_score);
END;
$body$$pf106m_def$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '17952b06bfc73c51f9cca551be60a74e' OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) THEN RAISE EXCEPTION 'PF106M_METADATA_DRIFT %',target; END IF;
END $patch$;
DO $patch$
DECLARE target regprocedure := 'public.swl_v59_spectator_box_source(uuid)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '03048c99dec8ad9cc8d3cf952f5e63cc' THEN RAISE EXCEPTION 'PF106M_DEPENDENCY_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf106m_def$CREATE OR REPLACE FUNCTION public.swl_v59_spectator_box_source(p_game_id uuid)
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
         FROM jsonb_each(CASE WHEN jsonb_typeof(e.event_data)='object' THEN swl_private.pf106_effective_payload(e,(SELECT g0.version FROM public.swl_live_games g0 WHERE g0.id=e.game_id)) ELSE '{}'::jsonb END) f
         WHERE f.key IN ('advance_cause', 'source', 'destination', 'advances', 'first_to', 'second_to', 'third_to', 'batter_base', 'batter_id', 'incoming_player_id', 'outgoing_player_id', 'out_runner_id', 'out_runner_ids', 'outs', 'outs_added', 'pitcher_id', 'plate_appearance_completed', 'player_id', 'rbi', 'reverts_version', 'swl_fielding_route', 'runner_id', 'runs', 'scope', 'scoring_player_ids','play_kind','retirements','safe_destinations','runs_before_final_out','last_out_player_id','ab','sf','compound_undo_available','errors_added','rbi_sources','error_only_run_sources','appeal_original_version','appeal_applied_version','appeal_removed_runs','appeal_kind','appealed_player_id','appealed_base','appeal_cl_scope','appeal_cl_review')) || jsonb_build_object('fielding_credits',swl_private.v59_visible_fielding(e.id,e.game_id))) AS data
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
$function$$pf106m_def$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '5eb86fa00ee646dd50da87268369fb66' OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) THEN RAISE EXCEPTION 'PF106M_METADATA_DRIFT %',target; END IF;
END $patch$;
DO $patch$
DECLARE target regprocedure := 'public.swl_v57_spectator_box_source(uuid)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '84cd5431d428e3c419d6834937b74c31' THEN RAISE EXCEPTION 'PF106M_DEPENDENCY_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf106m_def$CREATE OR REPLACE FUNCTION public.swl_v57_spectator_box_source(p_game_id uuid)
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
         FROM jsonb_each(CASE WHEN jsonb_typeof(e.event_data)='object' THEN swl_private.pf106_effective_payload(e,(SELECT g0.version FROM public.swl_live_games g0 WHERE g0.id=e.game_id)) ELSE '{}'::jsonb END) f
         WHERE f.key IN ('advance_cause', 'source', 'destination', 'advances', 'first_to', 'second_to', 'third_to', 'batter_base', 'batter_id', 'incoming_player_id', 'outgoing_player_id', 'out_runner_id', 'out_runner_ids', 'outs', 'outs_added', 'pitcher_id', 'plate_appearance_completed', 'player_id', 'rbi', 'reverts_version', 'runner_id', 'runs', 'scope', 'scoring_player_ids','play_kind','retirements','safe_destinations','runs_before_final_out','last_out_player_id','ab','sf','compound_undo_available','errors_added','rbi_sources','error_only_run_sources','appeal_original_version','appeal_applied_version','appeal_removed_runs','appeal_kind','appealed_player_id','appealed_base','appeal_cl_scope','appeal_cl_review'))) AS data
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
$function$$pf106m_def$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM 'be59d0ca498af019c030253a25ee921c' OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) THEN RAISE EXCEPTION 'PF106M_METADATA_DRIFT %',target; END IF;
END $patch$;
COMMIT;
