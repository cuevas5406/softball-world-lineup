-- PF106-B candidate. No application role receives EXECUTE. Do NOT install operationally.
BEGIN;
SET LOCAL lock_timeout='5s';
LOCK TABLE public.swl_live_games, public.swl_game_events IN ACCESS EXCLUSIVE MODE;
DO $deps$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_fourth_out_delta(jsonb,jsonb,integer,integer,text,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'aa3b11c83433ba21b2ba5a1b35524dd5'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf106_plan_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean)'::regprocedure) IS DISTINCT FROM 'e63242507182180d3bc605024c6cf8ff'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.swl_v53_inning_delta(jsonb,jsonb,integer,boolean,integer,integer,integer,integer)'::regprocedure) IS DISTINCT FROM '2f032cd9736dae4db7fd85f2075d3df5'
 THEN RAISE EXCEPTION 'PF106B_DEPENDENCY_DRIFT'; END IF;
END $deps$;

-- Pure reconstruction from pre-play score, never feed negative delta into PF53.
CREATE FUNCTION swl_private.pf106_score_from_prior(p_prior public.swl_live_games,p_runs integer)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $body$
DECLARE h integer; a integer; innings jsonb;
BEGIN
 IF p_runs IS NULL OR p_runs NOT BETWEEN 0 AND 4 THEN RAISE EXCEPTION 'PF106B_RUN_COUNT'; END IF;
 h:=p_prior.home_runs+CASE WHEN p_prior.is_top THEN 0 ELSE p_runs END;
 a:=p_prior.away_runs+CASE WHEN p_prior.is_top THEN p_runs ELSE 0 END;
 IF p_runs=0 THEN
   innings:=jsonb_build_object('home_innings',p_prior.home_innings,'away_innings',p_prior.away_innings);
 ELSE
   innings:=public.swl_v53_inning_delta(p_prior.home_innings,p_prior.away_innings,p_prior.inning,p_prior.is_top,
      p_prior.home_runs,p_prior.away_runs,h,a);
 END IF;
 RETURN (innings-'runs_added')||jsonb_build_object('home_runs',h,'away_runs',a);
END;
$body$;

-- Only corrected scoring fields are overlaid; the original raw event remains immutable.
-- APPEAL and UNDO_APPEAL are not PA, do not carry batter_id or pitch credits.
CREATE FUNCTION swl_private.pf106_effective_payload(e public.swl_game_events,p_version bigint)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path='' AS $body$
DECLARE marker public.swl_game_events%ROWTYPE;
BEGIN
 IF e.event_type IS DISTINCT FROM 'COMPOUND_OUT' THEN RETURN e.event_data; END IF;
 SELECT * INTO marker FROM public.swl_game_events m
 WHERE m.game_id=e.game_id AND m.version>e.version AND m.version<=p_version
 AND m.event_type IN ('BASE_APPEAL','UNDO_APPEAL')
 AND m.event_data->>'appeal_original_version'=e.version::text
 ORDER BY m.version DESC LIMIT 1;
 IF NOT FOUND THEN RETURN e.event_data; END IF;
 IF marker.event_type='UNDO_APPEAL' THEN RETURN e.event_data||jsonb_build_object('compound_undo_available',false); END IF;
 IF jsonb_typeof(marker.event_data->'score_overlay') IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'PF106B_CORRUPT_OVERLAY'; END IF;
 RETURN e.event_data||(marker.event_data->'score_overlay')||jsonb_build_object('appeal_applied_version',marker.version,'compound_undo_available',false);
END;
$body$;

-- Candidate implementation, private and inaccessible to all app roles.
-- First subset: upheld non-force fourth-out runner appeal; CL capture disabled;
-- explicit official-scoring review confirms H/VB/SF/E/PO/A unchanged.
CREATE FUNCTION swl_private.pf106_apply_fourth_out(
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
 IF runs<0 OR rbi<0 OR rbi>runs OR (e.event_data->>'sf'='1' AND (runs=0 OR rbi=0))
 THEN RAISE EXCEPTION 'PF106B_CLASSIFICATION_REVIEW_REQUIRED'; END IF;
 SELECT * INTO STRICT b FROM swl_private.pf103_before WHERE game_id=g.id AND version=e.version;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,b.prior);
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
   'score_overlay',revised,'removed_scorer_ids',plan->'removed_scorer_ids'),g.version+1);
 RETURN jsonb_build_object('id',g.id,'version',g.version+1,'action','BASE_APPEAL','appeal_original_version',e.version,'score',after_score);
END;
$body$;

-- Only undo latest appeal, never undo original play or add PA/IP. Audit is append-only.
CREATE FUNCTION swl_private.pf106_undo_fourth_out(p_game_id uuid,p_expected_version bigint)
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

REVOKE ALL ON FUNCTION swl_private.pf106_score_from_prior(public.swl_live_games,integer) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION swl_private.pf106_effective_payload(public.swl_game_events,bigint) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION swl_private.pf106_apply_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION swl_private.pf106_undo_fourth_out(uuid,bigint) FROM PUBLIC,anon,authenticated,service_role;

DO $pf106b_patch$
DECLARE target regprocedure := 'swl_private.game_batting(uuid,uuid)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '35433f5a973eb462f76ac3ddf452b2b7' THEN RAISE EXCEPTION 'PF106B_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf106b_def$CREATE OR REPLACE FUNCTION swl_private.game_batting(p_game uuid, p_player uuid DEFAULT NULL::uuid)
 RETURNS TABLE(player_id uuid, team_id uuid, ab bigint, h bigint, doubles bigint, triples bigint, hr bigint, rbi bigint, bb bigint, k bigint, sf bigint, r bigint)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with official_game as (
    select * from public.swl_live_games where id=p_game and status='OFFICIAL'
  ), active_events as (
    select e.event_type,e.batting_team_id,swl_private.pf106_effective_payload(e,g.version) as event_data from public.swl_game_events e join official_game g on g.id=e.game_id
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
      count(*) filter(where event_data->>'plate_appearance_completed'='true' and (event_type='STRIKE' or (event_type='COMPOUND_OUT' and event_data->>'play_kind'='DROPPED_THIRD_STRIKE'))) as k,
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
$function$$pf106b_def$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '53b065a3e9e791d45b59ae6401c19ed7' OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) THEN RAISE EXCEPTION 'PF106B_METADATA_DRIFT %',target; END IF;
END $pf106b_patch$;

DO $pf106b_patch$
DECLARE target regprocedure := 'public.swl_v59_spectator_box_source(uuid)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM 'f0194e0a686df224d7efee317f0deb56' THEN RAISE EXCEPTION 'PF106B_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf106b_def$CREATE OR REPLACE FUNCTION public.swl_v59_spectator_box_source(p_game_id uuid)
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
         WHERE f.key IN ('advance_cause', 'source', 'destination', 'advances', 'first_to', 'second_to', 'third_to', 'batter_base', 'batter_id', 'incoming_player_id', 'outgoing_player_id', 'out_runner_id', 'out_runner_ids', 'outs', 'outs_added', 'pitcher_id', 'plate_appearance_completed', 'player_id', 'rbi', 'reverts_version', 'swl_fielding_route', 'runner_id', 'runs', 'scope', 'scoring_player_ids','play_kind','retirements','safe_destinations','runs_before_final_out','last_out_player_id','ab','sf','compound_undo_available','errors_added','rbi_sources','error_only_run_sources','appeal_original_version','appeal_applied_version','appeal_removed_runs','appeal_kind','appealed_player_id','appealed_base')) || jsonb_build_object('fielding_credits',swl_private.v59_visible_fielding(e.id,e.game_id))) AS data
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
$function$$pf106b_def$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '03048c99dec8ad9cc8d3cf952f5e63cc' OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) THEN RAISE EXCEPTION 'PF106B_METADATA_DRIFT %',target; END IF;
END $pf106b_patch$;

DO $pf106b_patch$
DECLARE target regprocedure := 'public.swl_v57_spectator_box_source(uuid)'::regprocedure; metadata jsonb;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '6a872e521f48bdb6e7e3ef81b2745049' THEN RAISE EXCEPTION 'PF106B_DRIFT %',target; END IF;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE p.oid=target;
 EXECUTE $pf106b_def$CREATE OR REPLACE FUNCTION public.swl_v57_spectator_box_source(p_game_id uuid)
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
         WHERE f.key IN ('advance_cause', 'source', 'destination', 'advances', 'first_to', 'second_to', 'third_to', 'batter_base', 'batter_id', 'incoming_player_id', 'outgoing_player_id', 'out_runner_id', 'out_runner_ids', 'outs', 'outs_added', 'pitcher_id', 'plate_appearance_completed', 'player_id', 'rbi', 'reverts_version', 'runner_id', 'runs', 'scope', 'scoring_player_ids','play_kind','retirements','safe_destinations','runs_before_final_out','last_out_player_id','ab','sf','compound_undo_available','errors_added','rbi_sources','error_only_run_sources','appeal_original_version','appeal_applied_version','appeal_removed_runs','appeal_kind','appealed_player_id','appealed_base'))) AS data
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
$function$$pf106b_def$;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=target) IS DISTINCT FROM '84cd5431d428e3c419d6834937b74c31' OR metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE p.oid=target) THEN RAISE EXCEPTION 'PF106B_METADATA_DRIFT %',target; END IF;
END $pf106b_patch$;

COMMIT;
