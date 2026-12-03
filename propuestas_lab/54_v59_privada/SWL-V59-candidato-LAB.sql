-- Candidato sin autorización de instalación.
BEGIN;

DO $preflight_type$
BEGIN
  IF NOT EXISTS (
    SELECT FROM pg_catalog.pg_attribute
    WHERE attrelid='public.swl_game_events'::regclass AND attname='id'
      AND atttypid='pg_catalog.int8'::regtype AND NOT attisdropped
  ) OR NOT EXISTS (
    SELECT FROM pg_catalog.pg_constraint
    WHERE conrelid='public.swl_game_events'::regclass AND contype='u'
      AND pg_catalog.pg_get_constraintdef(oid)='UNIQUE (game_id, version)'
  ) THEN
    RAISE EXCEPTION 'SWL_V59_EVENT_SCHEMA_MISMATCH';
  END IF;
END;
$preflight_type$;

CREATE TABLE swl_private.v59_fielding_event (
  event_id bigint PRIMARY KEY REFERENCES public.swl_game_events(id) ON DELETE CASCADE,
  credits jsonb NOT NULL CHECK (jsonb_typeof(credits) = 'array')
);
ALTER TABLE swl_private.v59_fielding_event ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.v59_fielding_event FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.swl_v59_record_fielding_play(
  p_game_id uuid, p_expected_version bigint, p_action text, p_batter_id uuid,
  p_data jsonb, p_credits jsonb
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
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
    'OUT', 'DOUBLE_PLAY', 'ERROR', 'HIT_WITH_OUT', 'RUNNER_OUT', 'SACRIFICE_FLY'
  ) OR jsonb_typeof(p_data) IS DISTINCT FROM 'object' OR p_data ? 'fielding_credits' OR
     jsonb_typeof(p_credits) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'SWL_V59_FIELDING_INVALID' USING ERRCODE = '22023';
  END IF;
  IF jsonb_array_length(p_credits) NOT BETWEEN 1 AND 9 THEN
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
       OR position IS NULL OR position NOT IN ('P','C','1B','2B','3B','SS','LF','CF','RF')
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
      OR errors > 1 OR (errors > 0 AND p_action <> 'ERROR') THEN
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
    (actual_outs = 0 AND EXISTS (
      SELECT FROM jsonb_array_elements(p_credits) c WHERE c->'assist'='true'::jsonb
    )) OR jsonb_typeof(event.event_data) IS DISTINCT FROM 'object'
    OR event.event_data ? 'fielding_credits' THEN
    RAISE EXCEPTION 'SWL_V59_FIELDING_EVENT_MISMATCH' USING ERRCODE = '22023';
  END IF;

  INSERT INTO swl_private.v59_fielding_event(event_id, credits)
    VALUES (event.id, canonical);
  RETURN jsonb_build_object('game_id',g.id,'version',event.version);
END;
$function$;

REVOKE ALL ON FUNCTION public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TABLE swl_private.v59_public_player (
  player_id uuid PRIMARY KEY REFERENCES public.players(id) ON DELETE CASCADE,
  listed boolean NOT NULL DEFAULT false
);

ALTER TABLE swl_private.v59_public_player ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.v59_public_player FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.swl_v59_set_public_player(p_listed boolean) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  player uuid;
BEGIN
  SELECT i.player_id INTO player
    FROM swl_private.player_identity i WHERE i.account_id = auth.uid() FOR SHARE;
  IF player IS NULL OR p_listed IS NULL THEN
    RAISE EXCEPTION 'SWL_V59_PLAYER_LINK_REQUIRED' USING ERRCODE = '42501';
  END IF;
  INSERT INTO swl_private.v59_public_player (player_id, listed) VALUES (player, p_listed)
    ON CONFLICT (player_id) DO UPDATE SET listed = EXCLUDED.listed;
  RETURN p_listed;
END;
$function$;

CREATE FUNCTION public.swl_v59_public_players(p_term text DEFAULT NULL, p_player_id uuid DEFAULT NULL)
RETURNS TABLE (id uuid, name text, code text, number text, primary_position text,
  secondary_position text, photo_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT p.id, concat_ws(' ', p.first_name, p.last_name),
         p.universal_id::text, p.jersey_number::text, p.primary_position::text,
         to_jsonb(p)->>'secondary_position',
         CASE WHEN to_jsonb(p)->>'photo_url' ~ '^https://[^/@[:space:]?#]+(/[^[:space:]?#]*)?$'
              THEN to_jsonb(p)->>'photo_url' END
  FROM public.players p
  JOIN swl_private.v59_public_player visible ON visible.player_id=p.id AND visible.listed
  WHERE auth.uid() IS NOT NULL
    AND ((p_player_id IS NOT NULL AND p.id=p_player_id)
      OR (p_player_id IS NULL AND char_length(btrim(p_term)) BETWEEN 2 AND 100
        AND (strpos(lower(concat_ws(' ', p.first_name,p.last_name)), lower(btrim(p_term))) > 0
          OR upper(p.universal_id::text) = upper(btrim(p_term)))))
  ORDER BY lower(concat_ws(' ',p.first_name,p.last_name)), p.id
  LIMIT 25
$function$;

REVOKE ALL ON FUNCTION public.swl_v59_set_public_player(boolean),
  public.swl_v59_public_players(text,uuid) FROM PUBLIC, anon, authenticated, service_role;

-- Conservar firma/ACL de Box Score; abortar ante cualquier diferencia con
-- el cuerpo de la transacción de carreras limpias versionada.
DO $preflight$
BEGIN
  IF (SELECT md5(p.prosrc) FROM pg_catalog.pg_proc p
      WHERE p.oid=to_regprocedure('public.swl_v57_spectator_box_source(uuid)'))
      IS DISTINCT FROM '81484859fb10061c773f1e690e3a2f9b' THEN
    RAISE EXCEPTION 'SWL_V59_BOX_SOURCE_BASELINE_MISMATCH';
  END IF;
END;
$preflight$;

CREATE FUNCTION swl_private.v59_visible_fielding(p_event_id bigint, p_game_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT coalesce(jsonb_agg(c.value ORDER BY c.ordinality), '[]'::jsonb)
  FROM swl_private.v59_fielding_event f
  JOIN public.swl_game_events e ON e.id=f.event_id AND e.game_id=p_game_id
  JOIN public.swl_live_games g ON g.id=e.game_id
  CROSS JOIN LATERAL jsonb_array_elements(f.credits) WITH ORDINALITY c(value,ordinality)
  WHERE f.event_id=p_event_id AND auth.uid() IS NOT NULL
    AND g.status IN ('IN_PROGRESS','FINAL','OFFICIAL')
    AND NOT EXISTS (
      SELECT FROM public.swl_game_events undo
      WHERE undo.game_id=e.game_id AND undo.version>e.version AND undo.version<=g.version
        AND undo.event_type='UNDO_OUT' AND undo.event_data->>'reverts_version'=e.version::text
    )
    AND (auth.uid() IN (g.home_manager_id,g.away_manager_id)
      OR EXISTS (SELECT FROM swl_private.player_identity i
        WHERE i.account_id=auth.uid() AND i.player_id::text=c.value->>'player_id')
      OR EXISTS (SELECT FROM swl_private.v59_public_player p
        WHERE p.listed AND p.player_id::text=c.value->>'player_id'))
$function$;
REVOKE ALL ON FUNCTION swl_private.v59_visible_fielding(bigint,uuid) FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.swl_v59_event_fielding(p_game_id uuid,p_version bigint)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT coalesce(jsonb_object_agg(q.version::text,q.credits), '{}'::jsonb)
  FROM (
    SELECT e.version, swl_private.v59_visible_fielding(e.id,e.game_id) AS credits
    FROM public.swl_game_events e
    JOIN swl_private.v59_fielding_event f ON f.event_id=e.id
    JOIN public.swl_live_games g ON g.id=e.game_id
    WHERE e.game_id=p_game_id AND p_version IS NOT NULL AND e.version<=least(p_version,g.version)
  ) q WHERE q.credits<>'[]'::jsonb
$function$;
REVOKE ALL ON FUNCTION public.swl_v59_event_fielding(uuid,bigint) FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.swl_v59_spectator_box_source(p_game_id uuid)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $source$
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
         WHERE f.key IN ('advance_cause', 'source', 'destination', 'advances', 'first_to', 'second_to', 'third_to', 'batter_base', 'batter_id', 'incoming_player_id', 'outgoing_player_id', 'out_runner_id', 'out_runner_ids', 'outs', 'outs_added', 'pitcher_id', 'plate_appearance_completed', 'player_id', 'rbi', 'reverts_version', 'runner_id', 'runs', 'scope', 'scoring_player_ids')) || jsonb_build_object('fielding_credits',swl_private.v59_visible_fielding(e.id,e.game_id))) AS data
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
      'first_name',p.first_name,'last_name',p.last_name,'jersey_number',p.jersey_number) ORDER BY p.id),'[]'::jsonb)
      FROM player_ids i JOIN public.players p ON p.id=CASE
        WHEN i.id ~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN i.id::uuid END)
  )
  FROM public.swl_live_games g
  WHERE g.id=p_game_id AND (SELECT auth.uid()) IS NOT NULL
    AND g.status IN ('IN_PROGRESS','FINAL','OFFICIAL');
$source$;

CREATE FUNCTION swl_private.v59_event_has_fielder(p_data jsonb, p_player uuid)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path = ''
AS $function$
  SELECT EXISTS (
    SELECT FROM jsonb_array_elements(
      CASE WHEN jsonb_typeof(p_data->'fielding_credits')='array'
        THEN p_data->'fielding_credits' ELSE '[]'::jsonb END
    ) AS credit WHERE credit->>'player_id'=p_player::text
  )
$function$;
REVOKE ALL ON FUNCTION swl_private.v59_event_has_fielder(jsonb,uuid) FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.swl_v59_public_player_stats_page(
  p_player_id uuid,
  p_before_date timestamptz DEFAULT NULL,
  p_before_id uuid DEFAULT NULL,
  p_from timestamptz DEFAULT NULL,
  p_until timestamptz DEFAULT NULL,
  p_represented_team_id uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  actor uuid := auth.uid();
  player uuid := p_player_id;
  payload jsonb;
BEGIN
  IF actor IS NULL THEN
    RAISE EXCEPTION 'STATS_AUTH_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF (p_before_date IS NULL) <> (p_before_id IS NULL) THEN
    RAISE EXCEPTION 'STATS_CURSOR_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_from IS NOT NULL AND p_until IS NOT NULL AND p_from >= p_until THEN
    RAISE EXCEPTION 'STATS_PERIOD_INVALID' USING ERRCODE = '22023';
  END IF;
  IF player IS NULL OR NOT EXISTS (SELECT 1 FROM swl_private.v59_public_player p
      WHERE p.player_id=player AND p.listed) THEN
    RAISE EXCEPTION 'STATS_PLAYER_NOT_FOUND' USING ERRCODE = '22023';
  END IF;
  WITH page AS MATERIALIZED (
    SELECT g.id,g.created_at,g.home_team_id,g.away_team_id,g.version,
           coalesce((to_jsonb(g)->>'swl_cl_capture_enabled')::boolean,false) AS capture
    FROM public.swl_live_games g
    WHERE g.status='OFFICIAL'
      AND (p_from IS NULL OR g.created_at >= p_from)
      AND (p_until IS NULL OR g.created_at < p_until)
      AND (p_represented_team_id IS NULL OR (
        p_represented_team_id IN (g.home_team_id,g.away_team_id)
        AND (
          EXISTS (SELECT FROM public.swl_game_lineups l
            WHERE l.game_id=g.id AND l.team_id=p_represented_team_id
              AND (l.pitcher_id=player OR l.defensive_positions ? player::text
                OR l.lineup @> jsonb_build_array(jsonb_build_object('player_id',player))))
          OR EXISTS (SELECT FROM public.swl_v56_pitcher_changes c
            WHERE c.game_id=g.id AND c.team_id=p_represented_team_id
              AND c.version<=g.version AND player IN(c.old_pitcher_id,c.new_pitcher_id))
          OR EXISTS (SELECT FROM public.swl_game_events e
            WHERE e.game_id=g.id AND e.version<=g.version
              AND e.batting_team_id=p_represented_team_id
              AND (e.event_data->'scoring_player_ids' ? player::text
                OR e.event_data->'out_runner_ids' ? player::text
                OR player::text IN(e.event_data->>'batter_id',
                  e.event_data->>'runner_id',e.event_data->>'out_runner_id',
                  e.event_data->>'incoming_player_id',e.event_data->>'outgoing_player_id')))
          OR EXISTS (SELECT FROM public.swl_game_events e
            WHERE e.game_id=g.id AND e.version<=g.version
              AND e.batting_team_id IN (g.home_team_id,g.away_team_id)
              AND e.batting_team_id <> p_represented_team_id
              AND swl_private.v59_event_has_fielder(jsonb_build_object('fielding_credits',swl_private.v59_visible_fielding(e.id,e.game_id)),player))
        )
      ))
      AND (p_before_date IS NULL OR (g.created_at,g.id) < (p_before_date,p_before_id))
      AND (
          EXISTS (SELECT FROM public.swl_game_lineups l WHERE l.game_id=g.id AND
            (l.pitcher_id=player OR l.defensive_positions ? player::text
             OR l.lineup @> jsonb_build_array(jsonb_build_object('player_id',player))))
          OR EXISTS (SELECT FROM public.swl_v56_pitching_events p
            WHERE p.game_id=g.id AND p.pitcher_id=player AND p.version<=g.version)
          OR EXISTS (SELECT FROM public.swl_v56_pitcher_changes c
            WHERE c.game_id=g.id AND c.version<=g.version AND player IN(c.old_pitcher_id,c.new_pitcher_id))
          OR EXISTS (SELECT FROM public.swl_game_events e WHERE e.game_id=g.id
            AND e.version<=g.version AND (
            e.event_data->'scoring_player_ids' ? player::text OR
            e.event_data->'out_runner_ids' ? player::text OR
            player::text IN(e.event_data->>'batter_id', e.event_data->>'runner_id',
              e.event_data->>'out_runner_id',e.event_data->>'incoming_player_id',
              e.event_data->>'outgoing_player_id', e.event_data->>'pitcher_id')
            OR swl_private.v59_event_has_fielder(jsonb_build_object('fielding_credits',swl_private.v59_visible_fielding(e.id,e.game_id)),player)))
        )
    ORDER BY g.created_at DESC,g.id DESC
    LIMIT 6
  ), selected AS MATERIALIZED (
    SELECT * FROM page ORDER BY created_at DESC,id DESC LIMIT 5
  ), sources AS (
    SELECT s.created_at,s.id,
      public.swl_v59_spectator_box_source(s.id) ||
        jsonb_build_object('evidence',CASE WHEN s.capture
          THEN public.swl_v57_cl_box_evidence(s.id,s.version) ELSE '[]'::jsonb END) AS source
    FROM selected s
  ), team_ids AS (
    SELECT home_team_id AS id FROM selected UNION SELECT away_team_id FROM selected
  )
  SELECT jsonb_build_object(
    'player_id',player,
    'games',coalesce((SELECT jsonb_agg(source ORDER BY created_at DESC,id DESC) FROM sources),'[]'),
    'teams',coalesce((SELECT jsonb_agg(jsonb_build_object('id',t.id,'name',t.name) ORDER BY t.id)
      FROM public.teams t JOIN team_ids ids ON ids.id=t.id),'[]'),
    'next',CASE WHEN (SELECT count(*) FROM page)>5 THEN
      (SELECT jsonb_build_object('date',created_at,'id',id) FROM selected ORDER BY created_at,id LIMIT 1)
      ELSE NULL END
  ) INTO payload;
  RETURN payload;
END;
$function$;
REVOKE ALL ON FUNCTION public.swl_v59_public_player_stats_page(
  uuid,timestamptz,uuid,timestamptz,timestamptz,uuid) FROM PUBLIC, anon, authenticated, service_role;

CREATE TABLE swl_private.v59_sponsor_campaign (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 120),
  image_url text NOT NULL CHECK (image_url ~ '^https://[^/@[:space:]]+(/|$)'),
  website text CHECK (website ~ '^https://[^/@[:space:]]+(/|$)'),
  contact_url text CHECK (contact_url ~ '^https://[^/@[:space:]]+(/|$)'),
  whatsapp text CHECK (whatsapp ~ '^[1-9][0-9]{7,14}$'),
  phone text CHECK (phone ~ '^[1-9][0-9]{7,14}$'),
  enabled boolean NOT NULL DEFAULT false,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL CHECK (ends_at > starts_at),
  team_id uuid REFERENCES public.teams(id),
  revision integer NOT NULL DEFAULT 0 CHECK (revision >= 0),
  CHECK (num_nonnulls(website, contact_url, whatsapp, phone) > 0)
);

ALTER TABLE swl_private.v59_sponsor_campaign ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.v59_sponsor_campaign FROM PUBLIC, anon, authenticated, service_role;

CREATE TABLE swl_private.v59_ad_admin (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE
);
ALTER TABLE swl_private.v59_ad_admin ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE swl_private.v59_ad_admin FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.swl_v59_sponsor_campaigns(p_teams uuid[] DEFAULT '{}')
RETURNS TABLE (name text, image text, destination text, website text, whatsapp text,
  phone text, starts timestamptz, ends timestamptz, enabled boolean, scope text, target uuid)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT c.name, c.image_url, c.contact_url, c.website, c.whatsapp, c.phone,
    c.starts_at, c.ends_at, c.enabled,
    CASE WHEN c.team_id IS NULL THEN 'general' ELSE 'team' END, c.team_id
  FROM swl_private.v59_sponsor_campaign c
  WHERE auth.uid() IS NOT NULL AND c.enabled
    AND c.starts_at <= now() AND c.ends_at > now()
    AND (c.team_id IS NULL OR (cardinality(p_teams) <= 2 AND c.team_id = ANY(p_teams)))
  ORDER BY (c.team_id IS NOT NULL) DESC, c.starts_at DESC, c.id
  LIMIT 10
$function$;

CREATE FUNCTION public.swl_v59_manage_sponsor(
  p_id uuid DEFAULT NULL, p_revision integer DEFAULT NULL, p_data jsonb DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  campaign swl_private.v59_sponsor_campaign%ROWTYPE;
BEGIN
  IF NOT EXISTS (SELECT FROM swl_private.v59_ad_admin a WHERE a.user_id=auth.uid()) THEN
    RAISE EXCEPTION 'SWL_V59_BACKOFFICE_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_data IS NULL THEN
    RETURN coalesce((SELECT jsonb_agg(to_jsonb(c) ORDER BY c.starts_at DESC, c.id)
      FROM swl_private.v59_sponsor_campaign c),'[]'::jsonb);
  END IF;
  IF jsonb_typeof(p_data) <> 'object' OR jsonb_typeof(p_data->'enabled') IS DISTINCT FROM 'boolean' THEN
    RAISE EXCEPTION 'SWL_V59_CAMPAIGN_INVALID' USING ERRCODE = '22023';
  END IF;
  IF p_id IS NOT NULL THEN
    SELECT c.* INTO STRICT campaign FROM swl_private.v59_sponsor_campaign c WHERE c.id=p_id FOR UPDATE;
    IF campaign.revision IS DISTINCT FROM p_revision THEN
      RAISE EXCEPTION 'SWL_V59_CAMPAIGN_CHANGED' USING ERRCODE = '40001';
    END IF;
  END IF;
  INSERT INTO swl_private.v59_sponsor_campaign
    (id,name,image_url,website,contact_url,whatsapp,phone,enabled,starts_at,ends_at,team_id,revision)
  VALUES (coalesce(p_id,gen_random_uuid()),btrim(p_data->>'name'),btrim(p_data->>'image_url'),
    nullif(btrim(p_data->>'website'),''),nullif(btrim(p_data->>'contact_url'),''),
    nullif(btrim(p_data->>'whatsapp'),''),nullif(btrim(p_data->>'phone'),''),
    (p_data->>'enabled')::boolean,(p_data->>'starts_at')::timestamptz,
    (p_data->>'ends_at')::timestamptz,nullif(p_data->>'team_id','')::uuid,
    CASE WHEN p_id IS NULL THEN 0 ELSE campaign.revision+1 END)
  ON CONFLICT (id) DO UPDATE SET
    name=excluded.name,image_url=excluded.image_url,website=excluded.website,
    contact_url=excluded.contact_url,whatsapp=excluded.whatsapp,phone=excluded.phone,
    enabled=excluded.enabled,starts_at=excluded.starts_at,ends_at=excluded.ends_at,
    team_id=excluded.team_id,revision=excluded.revision
  RETURNING * INTO campaign;
  RETURN to_jsonb(campaign);
END;
$function$;

REVOKE ALL ON FUNCTION public.swl_v59_sponsor_campaigns(uuid[]),
  public.swl_v59_manage_sponsor(uuid,integer,jsonb) FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON FUNCTION public.swl_v59_spectator_box_source(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_event_fielding(uuid,bigint),
  public.swl_v59_spectator_box_source(uuid),
  public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb),
  public.swl_v59_set_public_player(boolean), public.swl_v59_public_players(text,uuid),
  public.swl_v59_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid),
  public.swl_v59_sponsor_campaigns(uuid[]),
  public.swl_v59_manage_sponsor(uuid,integer,jsonb) TO authenticated;
COMMIT;
