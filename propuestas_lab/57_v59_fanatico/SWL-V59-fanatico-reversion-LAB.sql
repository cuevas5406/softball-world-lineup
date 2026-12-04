-- Candidato para LAB wgeziptdoabyicufnrfk. Requiere autorización independiente.
BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL search_path=pg_catalog;
DO $check$ BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.swl_v59_public_players(text,uuid)')) IS DISTINCT FROM '4b8c2664997742d6029e133835c27768' THEN
    RAISE EXCEPTION 'Dependencia distinta: public.swl_v59_public_players(text,uuid)';
  END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.swl_v59_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)')) IS DISTINCT FROM '4101563f9a76030d137c3ab08e222783' THEN
    RAISE EXCEPTION 'Dependencia distinta: public.swl_v59_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)';
  END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.swl_v59_spectator_box_source(uuid)')) IS DISTINCT FROM '32b6038acd09a4ece3a7c629ea0c81d8' THEN
    RAISE EXCEPTION 'Dependencia distinta: public.swl_v59_spectator_box_source(uuid)';
  END IF;
END $check$;

CREATE OR REPLACE FUNCTION public.swl_v59_public_players(p_term text DEFAULT NULL, p_player_id uuid DEFAULT NULL)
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

CREATE OR REPLACE FUNCTION public.swl_v59_public_player_stats_page(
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

CREATE OR REPLACE FUNCTION public.swl_v59_spectator_box_source(p_game_id uuid)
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

ALTER PUBLICATION supabase_realtime DROP TABLE public.swl_v59_fan_game_updates;
DROP TRIGGER swl_v59_fan_game_changed ON public.swl_live_games;
DROP FUNCTION swl_private.v59_fan_game_changed();
DROP TABLE public.swl_v59_fan_game_updates;
DROP FUNCTION public.swl_v59_fan_players(text,uuid,uuid,integer,integer),
  public.swl_v59_fan_team_search(text),
  public.swl_v59_fan_my_visibility(),
  public.swl_v59_fan_game(uuid);
DROP FUNCTION swl_private.v59_fan_can_list(uuid);
DO $check$ BEGIN
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.swl_v59_public_players(text,uuid)')) IS DISTINCT FROM '404f9ddf1f6221bc2ded6b1375478bdd' THEN
    RAISE EXCEPTION 'Dependencia distinta: public.swl_v59_public_players(text,uuid)';
  END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.swl_v59_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)')) IS DISTINCT FROM '29b6eff9aa69db267e67e8d975153c3a' THEN
    RAISE EXCEPTION 'Dependencia distinta: public.swl_v59_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)';
  END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.swl_v59_spectator_box_source(uuid)')) IS DISTINCT FROM '9214f0ae117328d15c2dd9aaecfa0ffd' THEN
    RAISE EXCEPTION 'Dependencia distinta: public.swl_v59_spectator_box_source(uuid)';
  END IF;
END $check$;
COMMIT;
