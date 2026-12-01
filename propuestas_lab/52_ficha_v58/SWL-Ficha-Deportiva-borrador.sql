-- Borrador no autorizado para instalación. Revisar proyección de datos y probar permisos.
BEGIN;
CREATE FUNCTION public.swl_v58_public_player_stats_page(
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
  IF player IS NULL OR NOT EXISTS (SELECT 1 FROM public.players WHERE id=player) THEN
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
              e.event_data->>'outgoing_player_id', e.event_data->>'pitcher_id')))
        )
    ORDER BY g.created_at DESC,g.id DESC
    LIMIT 6
  ), selected AS MATERIALIZED (
    SELECT * FROM page ORDER BY created_at DESC,id DESC LIMIT 5
  ), sources AS (
    SELECT s.created_at,s.id,
      public.swl_v57_spectator_box_source(s.id) ||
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
REVOKE ALL ON FUNCTION public.swl_v58_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v58_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid) TO authenticated;
-- Verificación de ACL dentro de la misma transacción de ensayo.
DO $check$
DECLARE
  signature text := 'public.swl_v58_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)';
BEGIN
  IF has_function_privilege('anon', signature, 'EXECUTE') THEN
    RAISE EXCEPTION 'FICHA_ANON_EXECUTE';
  END IF;
  IF NOT has_function_privilege('authenticated', signature, 'EXECUTE') THEN
    RAISE EXCEPTION 'FICHA_AUTH_EXECUTE_MISSING';
  END IF;
END;
$check$;
ROLLBACK;
