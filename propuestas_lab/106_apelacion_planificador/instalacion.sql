-- PF106-A: private appeal reconciliation planner; NO live mutation or public RPC.
-- Independent authorization required even for isolated installation/reversal.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $dependency$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='swl_private.pf103_record(uuid,bigint,uuid,jsonb)'::regprocedure)
    IS DISTINCT FROM '48d8461982ad260739a8f85ff63c6a14' THEN
   RAISE EXCEPTION 'PF106_DEPENDENCY_DRIFT';
 END IF;
END $dependency$;

-- Pure calculation: inputs must come from the locked authoritative event and PF103 snapshot.
-- Scope: upheld fourth-out appeal against a surviving RUNNER of a completed half.
-- Not a new play, and not an authorization to write the returned delta.
CREATE FUNCTION swl_private.pf106_fourth_out_delta(
 p_event jsonb, p_prior jsonb, p_source integer, p_base integer,
 p_kind text, p_force boolean, p_window_confirmed boolean)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $body$
DECLARE
 ids uuid[]; destinations jsonb; scoring integer[]; run_ids uuid[];
 removed integer[]; removed_ids uuid[]; retained_ids uuid[];
 rbi_sources integer[]; removed_rbi integer[]; rbi_count integer;
 caught boolean; dest integer; s integer; x jsonb; id uuid; rbi_delta integer;
BEGIN
 IF p_window_confirmed IS DISTINCT FROM true OR p_force IS NULL
   OR p_source IS NULL OR p_source NOT BETWEEN 1 AND 3
   OR p_base IS NULL OR p_base NOT BETWEEN 1 AND 4
   OR p_kind IS NULL OR p_kind NOT IN ('MISSED_BASE','EARLY_RETOUCH')
   OR jsonb_typeof(p_event) IS DISTINCT FROM 'object'
   OR jsonb_typeof(p_prior) IS DISTINCT FROM 'object'
   OR coalesce(p_prior->>'outs','') !~ '^[0-2]$'
   OR coalesce(p_event->>'outs_added','') !~ '^[1-3]$'
   OR coalesce(p_event->>'runs','') !~ '^[1-4]$'
   OR coalesce(p_event->>'rbi','') !~ '^[0-4]$'
   OR p_event->'compound_undo_available' IS DISTINCT FROM 'true'::jsonb
   OR p_event->'plate_appearance_completed' IS DISTINCT FROM 'true'::jsonb
   OR jsonb_typeof(p_event->'retirements') IS DISTINCT FROM 'array'
   OR jsonb_typeof(p_event->'safe_destinations') IS DISTINCT FROM 'object'
   OR jsonb_typeof(p_event->'scoring_player_ids') IS DISTINCT FROM 'array'
   OR jsonb_typeof(p_event->'runs_before_final_out') IS DISTINCT FROM 'array'
   OR jsonb_typeof(p_prior->'swl_base_players') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'PF106_INPUT_OR_WINDOW'; END IF;
 IF (p_prior->>'outs')::int+(p_event->>'outs_added')::int<>3
   OR jsonb_array_length(p_event->'retirements')<>(p_event->>'outs_added')::int
   OR jsonb_array_length(p_prior->'swl_base_players')<>3
 THEN RAISE EXCEPTION 'PF106_NOT_COMPLETED_HALF'; END IF;
 ids:=ARRAY[(p_event->>'batter_id')::uuid,
    (p_prior->'swl_base_players'->>0)::uuid,
    (p_prior->'swl_base_players'->>1)::uuid,
    (p_prior->'swl_base_players'->>2)::uuid];
 IF ids[1] IS NULL OR EXISTS (
   SELECT 1 FROM unnest(ids) u(v) WHERE v IS NOT NULL GROUP BY v HAVING count(*)>1)
 THEN RAISE EXCEPTION 'PF106_IDENTITY'; END IF;
 destinations:=p_event->'safe_destinations';
 caught:=EXISTS(SELECT 1 FROM jsonb_array_elements(p_event->'retirements') r WHERE r->>'kind'='CATCH');
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_event->'retirements') r WHERE r->>'source'=p_source::text)
   OR ids[p_source+1] IS NULL OR coalesce(destinations->>p_source::text,'') !~ '^[1-4]$'
 THEN RAISE EXCEPTION 'PF106_INELIGIBLE_RUNNER'; END IF;
 dest:=(destinations->>p_source::text)::int;
 IF (p_kind='EARLY_RETOUCH' AND (NOT caught OR p_force OR p_base<>p_source))
   OR (p_kind='MISSED_BASE' AND (p_base<=p_source OR p_base>dest
     OR (p_force AND (caught OR p_base<>p_source+1))))
 THEN RAISE EXCEPTION 'PF106_INVALID_RULING'; END IF;
 -- Do not infer a force from the final occupied bases. The confirmed
 -- ruling is explicit, but the original force chain must at least exist.
 IF p_force THEN
   FOR s IN 0..p_source-1 LOOP
     IF ids[s+1] IS NULL OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_event->'retirements') r WHERE r->>'source'=s::text) THEN RAISE EXCEPTION 'PF106_FORCE_CHAIN'; END IF;
   END LOOP;
 END IF;
 scoring:=ARRAY[]::int[];
 run_ids:=ARRAY[]::uuid[];
 FOR x IN SELECT value FROM jsonb_array_elements(p_event->'runs_before_final_out') LOOP
   IF jsonb_typeof(x) IS DISTINCT FROM 'number' OR x::text !~ '^[0-3]$'
   THEN RAISE EXCEPTION 'PF106_RUN_SOURCE'; END IF;
   s:=x::text::int; id:=ids[s+1];
   IF id IS NULL OR s=ANY(scoring) OR destinations->>s::text IS DISTINCT FROM '4'
      OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_event->'retirements') r WHERE r->>'source'=s::text)
   THEN RAISE EXCEPTION 'PF106_RUN_SOURCE'; END IF;
   scoring:=array_append(scoring,s); run_ids:=array_append(run_ids,id);
 END LOOP;
 IF cardinality(scoring)<>(p_event->>'runs')::int
    OR to_jsonb(run_ids) IS DISTINCT FROM p_event->'scoring_player_ids'
 THEN RAISE EXCEPTION 'PF106_RUN_IDENTITY_MISMATCH'; END IF;
 SELECT coalesce(array_agg(src ORDER BY src),ARRAY[]::int[]) INTO removed
 FROM unnest(scoring) q(src) WHERE p_force OR src<=p_source;
 IF cardinality(removed)=0 THEN RAISE EXCEPTION 'PF106_NO_RUN_REMOVED'; END IF;
 SELECT coalesce(array_agg(ids[src+1] ORDER BY src),ARRAY[]::uuid[]) INTO removed_ids FROM unnest(removed) q(src);
 SELECT coalesce(array_agg(ids[src+1] ORDER BY src),ARRAY[]::uuid[]) INTO retained_ids FROM unnest(scoring) q(src) WHERE NOT src=ANY(removed);
 rbi_count:=(p_event->>'rbi')::int;
 IF rbi_count>cardinality(scoring) THEN RAISE EXCEPTION 'PF106_RBI_COUNT'; END IF;
 IF p_event ? 'rbi_sources' THEN
   IF jsonb_typeof(p_event->'rbi_sources') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'PF106_RBI_SOURCE'; END IF;
   rbi_sources:=ARRAY[]::int[];
   FOR x IN SELECT value FROM jsonb_array_elements(p_event->'rbi_sources') LOOP
     IF jsonb_typeof(x) IS DISTINCT FROM 'number' OR x::text !~ '^[0-3]$' THEN RAISE EXCEPTION 'PF106_RBI_SOURCE'; END IF;
     s:=x::text::int;
     IF NOT s=ANY(scoring) OR s=ANY(rbi_sources) THEN RAISE EXCEPTION 'PF106_RBI_SOURCE'; END IF;
     rbi_sources:=array_append(rbi_sources,s);
   END LOOP;
   IF cardinality(rbi_sources)<>rbi_count THEN RAISE EXCEPTION 'PF106_RBI_COUNT'; END IF;
 ELSIF rbi_count=0 THEN rbi_sources:=ARRAY[]::int[];
 ELSIF rbi_count=cardinality(scoring) THEN rbi_sources:=scoring;
 ELSE rbi_sources:=NULL;
 END IF;
 IF rbi_sources IS NOT NULL THEN
   SELECT coalesce(array_agg(src ORDER BY src),ARRAY[]::int[]) INTO removed_rbi FROM unnest(rbi_sources) q(src) WHERE src=ANY(removed);
   rbi_delta:=-cardinality(removed_rbi);
 END IF;
 RETURN jsonb_build_object(
   'appealed_player_id',ids[p_source+1],'appealed_source',p_source,'appealed_base',p_base,
   'ruling',p_kind,'force',p_force,'removed_sources',to_jsonb(removed),
   'removed_scorer_ids',to_jsonb(removed_ids),'retained_scorer_ids',to_jsonb(retained_ids),
   'runs_delta',-cardinality(removed),'rbi_delta',rbi_delta,'removed_rbi_sources',to_jsonb(removed_rbi),
   'outs_delta',0,'pitching_outs_delta',0,'pa_delta',0,'pitch_delta',0,
   'requires_scoring_review',true,'apply_allowed',false);
END
$body$;

-- Authoritative lookup; no public grant, no write, no claim that an
-- umpire's real-world appeal window can be proven by version alone.
CREATE FUNCTION swl_private.pf106_plan_fourth_out(
 p_game_id uuid, p_expected_version bigint, p_source integer, p_base integer,
 p_kind text, p_force boolean, p_window_confirmed boolean)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path='' AS $body$
DECLARE
 g public.swl_live_games%ROWTYPE; e public.swl_game_events%ROWTYPE;
 b swl_private.pf103_before%ROWTYPE; prior public.swl_live_games%ROWTYPE; result jsonb;
BEGIN
 SELECT * INTO STRICT g FROM public.swl_live_games WHERE id=p_game_id;
 IF g.version IS DISTINCT FROM p_expected_version OR g.status IS DISTINCT FROM 'IN_PROGRESS'
   OR coalesce(g.swl_home_signed,false) OR coalesce(g.swl_away_signed,false)
   OR g.swl_cancel_requested_by IS NOT NULL OR g.swl_finish_requested_by IS NOT NULL
   OR g.swl_knockout_pending IS NOT NULL THEN RAISE EXCEPTION 'PF106_STALE_OR_FINAL'; END IF;
 SELECT * INTO STRICT e FROM public.swl_game_events WHERE game_id=g.id AND version=g.version;
 IF e.event_type IS DISTINCT FROM 'COMPOUND_OUT' THEN RAISE EXCEPTION 'PF106_NOT_LATEST_COMPOUND'; END IF;
 SELECT * INTO STRICT b FROM swl_private.pf103_before WHERE game_id=g.id AND version=e.version;
 prior:=jsonb_populate_record(NULL::public.swl_live_games,b.prior);
 IF prior.id IS DISTINCT FROM g.id OR prior.version IS DISTINCT FROM e.version-1
   OR prior.inning IS DISTINCT FROM e.inning OR prior.is_top IS DISTINCT FROM e.is_top
   OR prior.status IS DISTINCT FROM 'IN_PROGRESS' OR g.outs IS DISTINCT FROM 0
   OR g.is_top IS DISTINCT FROM (NOT prior.is_top)
   OR g.inning IS DISTINCT FROM (prior.inning+CASE WHEN prior.is_top THEN 0 ELSE 1 END)
   OR e.batting_team_id IS DISTINCT FROM (CASE WHEN prior.is_top THEN prior.away_team_id ELSE prior.home_team_id END)
   OR e.event_data->>'pitcher_id' IS DISTINCT FROM b.pitcher_id::text
 THEN RAISE EXCEPTION 'PF106_SNAPSHOT_MISMATCH'; END IF;
 result:=swl_private.pf106_fourth_out_delta(e.event_data,b.prior,p_source,p_base,p_kind,p_force,p_window_confirmed);
 IF g.home_runs IS DISTINCT FROM (prior.home_runs + CASE WHEN prior.is_top THEN 0 ELSE (e.event_data->>'runs')::int END)
   OR g.away_runs IS DISTINCT FROM (prior.away_runs + CASE WHEN prior.is_top THEN (e.event_data->>'runs')::int ELSE 0 END)
 THEN RAISE EXCEPTION 'PF106_SCORE_MISMATCH'; END IF;
 RETURN result||jsonb_build_object('game_id',g.id,'original_version',e.version,
   'original_inning',e.inning,'original_is_top',e.is_top,'original_batter_id',e.event_data->'batter_id',
   'original_pitcher_id',e.event_data->'pitcher_id');
END
$body$;

REVOKE ALL ON FUNCTION swl_private.pf106_fourth_out_delta(jsonb,jsonb,integer,integer,text,boolean,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION swl_private.pf106_plan_fourth_out(uuid,bigint,integer,integer,text,boolean,boolean) FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
