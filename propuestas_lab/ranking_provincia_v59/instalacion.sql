BEGIN;
SET LOCAL lock_timeout = '5s';

-- Candidato. Requiere autorización de ensayo o instalación.
DO $dependencies$
BEGIN
  IF to_regprocedure('swl_private.game_batting(uuid,uuid)') IS NULL
     OR to_regprocedure('swl_private.v59_fan_can_list(uuid)') IS NULL
     OR to_regprocedure('public.swl_v59_fan_players(text,uuid,uuid,integer,integer)') IS NULL
  THEN
    RAISE EXCEPTION 'SWL_RANKING_DEPENDENCY_MISSING';
  END IF;
END;
$dependencies$;

CREATE FUNCTION public.swl_v59_player_average_by_province(p_province text)
RETURNS TABLE (place bigint, name text, hits bigint, home_runs bigint, at_bats bigint, appearances bigint, games bigint, average numeric, player_id uuid, photo_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $ranking$
  WITH period AS (
    SELECT date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') AS starts
    WHERE auth.uid() IS NOT NULL AND nullif(btrim(p_province),'') IS NOT NULL
  ), totals AS (
    SELECT batting.player_id, sum(batting.h)::bigint AS hits,
           sum(batting.hr)::bigint AS home_runs, sum(batting.ab)::bigint AS at_bats,
           sum(batting.ab + batting.bb + batting.sf)::bigint AS appearances,
           count(DISTINCT g.id) AS games
    FROM period p
    JOIN public.swl_live_games g ON g.status = 'OFFICIAL'
      AND g.created_at >= (p.starts AT TIME ZONE 'America/Santo_Domingo')
      AND g.created_at < ((p.starts + interval '1 year') AT TIME ZONE 'America/Santo_Domingo')
    CROSS JOIN LATERAL swl_private.game_batting(g.id, NULL::uuid) batting
    JOIN public.teams represented ON represented.id = batting.team_id
      AND lower(btrim(represented.province::text)) = lower(btrim(p_province))
    WHERE batting.ab + batting.bb + batting.sf > 0
    GROUP BY batting.player_id
    HAVING sum(batting.ab) > 0
       AND sum(batting.ab + batting.bb + batting.sf) * 2 >= 5 * count(DISTINCT g.id)
  ), listed AS (
    SELECT t.player_id, concat_ws(' ', p.first_name, p.last_name) AS name,
           t.hits, t.home_runs, t.at_bats, t.appearances, t.games,
           t.hits::numeric / t.at_bats AS average
    FROM totals t
    JOIN public.players p ON p.id = t.player_id
    WHERE swl_private.v59_fan_can_list(t.player_id)
  ), ranked AS MATERIALIZED (
    SELECT rank() OVER (ORDER BY l.average DESC) AS place, l.*
    FROM listed l
    ORDER BY l.average DESC, l.at_bats DESC, l.name, l.player_id
    LIMIT 20
  )
  SELECT r.place, r.name, r.hits, r.home_runs, r.at_bats, r.appearances,
         r.games, r.average, r.player_id, profile.photo_url
  FROM ranked r
  LEFT JOIN LATERAL public.swl_v59_fan_players(
    p_player_id => r.player_id, p_limit => 1
  ) profile ON true
  ORDER BY r.average DESC, r.at_bats DESC, r.name, r.player_id;
$ranking$;

REVOKE ALL ON FUNCTION public.swl_v59_player_average_by_province(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_player_average_by_province(text) TO authenticated;

CREATE FUNCTION public.swl_v59_ranking_provinces()
RETURNS TABLE (province text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $provinces$
  SELECT min(btrim(t.province::text)) AS province
  FROM public.teams t
  WHERE auth.uid() IS NOT NULL
    AND nullif(btrim(t.province::text), '') IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.swl_live_games g
      WHERE g.status = 'OFFICIAL'
        AND t.id IN (g.home_team_id,g.away_team_id)
        AND date_trunc('year', g.created_at AT TIME ZONE 'America/Santo_Domingo') =
            date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo')
    )
  GROUP BY lower(btrim(t.province::text))
  ORDER BY province;
$provinces$;
REVOKE ALL ON FUNCTION public.swl_v59_ranking_provinces()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_ranking_provinces() TO authenticated;
COMMIT;
