-- ENSAYO NO AUTORIZADO PARA EJECUCIÓN EN LAB.
BEGIN;
SET LOCAL lock_timeout = '5s';
-- PROPUESTA LAB. No ejecutar sin autorización expresa.

CREATE FUNCTION public.swl_v58_confirmed_schedule()
RETURNS TABLE(challenge_id uuid, game_id uuid, home_team_id uuid, away_team_id uuid, scheduled_at timestamptz, stadium text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
 SELECT c.id, c.game_id, c.home_team_id, c.away_team_id, c.scheduled_at, c.stadium::text
 FROM public.swl_v56_challenges c
 LEFT JOIN public.swl_live_games g ON g.id = c.game_id
 WHERE auth.uid() IS NOT NULL
   AND c.status = 'ACCEPTED'
   AND c.away_team_id IS NOT NULL
   AND (c.game_id IS NULL OR g.status = 'SCHEDULED')
 ORDER BY c.scheduled_at, c.id
$$;
REVOKE ALL ON FUNCTION public.swl_v58_confirmed_schedule() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v58_confirmed_schedule() TO authenticated;
DO $$
BEGIN
 IF has_function_privilege('anon','public.swl_v58_confirmed_schedule()','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.swl_v58_confirmed_schedule()','EXECUTE')
 THEN RAISE EXCEPTION 'SCHEDULE_PRIVILEGES_INVALID'; END IF;
END $$;
-- Pendiente: pruebas aisladas con identidades independientes y fixtures
-- de retos aceptados, pendientes, rechazados y partidos cancelados.
-- No instalar esta propuesta hasta completar dichas pruebas.


-- Borrador no autorizado para instalación. Revisar proyección de datos y probar permisos.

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


-- Propuesta de ensayo: no instalar sin autorización expresa.

CREATE FUNCTION public.swl_v58_runner_card(p_game_id uuid, p_version bigint, p_base integer)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT jsonb_build_object(
    'player_id', p.id, 'universal_id', p.universal_id,
    'first_name', p.first_name, 'last_name', p.last_name,
    'jersey_number', p.jersey_number, 'game_version', r.game_version,
    'team_id', CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END)
  FROM public.swl_v56_runner_identity r
  JOIN public.swl_live_games g ON g.id=r.game_id
  JOIN public.players p ON p.id=CASE p_base
    WHEN 1 THEN r.first_player_id WHEN 2 THEN r.second_player_id
    WHEN 3 THEN r.third_player_id END
  WHERE auth.uid() IS NOT NULL AND p_base IN (1,2,3)
    AND g.id=p_game_id AND g.status='IN_PROGRESS'
    AND g.version=p_version AND r.game_version=p_version;
$function$;
REVOKE ALL ON FUNCTION public.swl_v58_runner_card(uuid,bigint,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v58_runner_card(uuid,bigint,integer) TO authenticated;
DO $check$
BEGIN
  IF has_function_privilege('anon','public.swl_v58_runner_card(uuid,bigint,integer)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.swl_v58_runner_card(uuid,bigint,integer)','EXECUTE')
  THEN RAISE EXCEPTION 'RUNNER_CARD_ACL_INVALID'; END IF;
END;
$check$;

DO $test$
DECLARE
  signature text;
BEGIN
  FOREACH signature IN ARRAY ARRAY[
    'public.swl_v58_confirmed_schedule()',
    'public.swl_v58_runner_card(uuid,bigint,integer)',
    'public.swl_v58_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)'
  ] LOOP
    IF has_function_privilege('anon',signature,'EXECUTE')
      OR NOT has_function_privilege('authenticated',signature,'EXECUTE')
    THEN RAISE EXCEPTION 'ACL_INVALID: %',signature; END IF;
    IF NOT EXISTS (SELECT FROM pg_proc WHERE oid=to_regprocedure(signature)
      AND provolatile='s' AND prosecdef
      AND proconfig @> ARRAY['search_path=""'])
    THEN RAISE EXCEPTION 'FUNCTION_CONTRACT_INVALID: %',signature; END IF;
  END LOOP;
END;
$test$;
-- Simular una sesión sin identidad autenticada.
SELECT set_config('request.jwt.claims','{}',true);
SELECT set_config('request.jwt.claim.sub','',true);
DO $test$
BEGIN
  IF auth.uid() IS NOT NULL THEN RAISE EXCEPTION 'TEST_SESSION_NOT_ANONYMOUS'; END IF;
  IF EXISTS (SELECT FROM public.swl_v58_confirmed_schedule())
    THEN RAISE EXCEPTION 'SCHEDULE_AUTH_BYPASS'; END IF;
  IF public.swl_v58_runner_card(NULL,NULL,1) IS NOT NULL
    THEN RAISE EXCEPTION 'RUNNER_AUTH_BYPASS'; END IF;
  BEGIN
    PERFORM public.swl_v58_public_player_stats_page(NULL);
    RAISE EXCEPTION 'STATS_AUTH_BYPASS';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$test$;
-- Las pruebas con usuarios y partidos sintéticos deben añadirse y ejecutarse
-- antes de preparar cualquier instalación definitiva.

ROLLBACK;
