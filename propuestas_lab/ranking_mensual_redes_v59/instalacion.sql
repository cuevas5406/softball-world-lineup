BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE FUNCTION public.swl_v59_backoffice_monthly_batting(
  p_month date, p_category text, p_province text DEFAULT NULL,
  p_municipality text DEFAULT NULL
)
RETURNS TABLE (
  place bigint, player_id uuid, name text, hits bigint, home_runs bigint,
  rbi bigint, average numeric, appearances bigint, games bigint
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $ranking$
DECLARE
  month_start timestamptz;
  month_end timestamptz;
  province_key text;
BEGIN
  PERFORM swl_private.pf_backoffice_require('sponsors');
  IF p_month IS NULL OR NOT isfinite(p_month) OR extract(day FROM p_month) <> 1
     OR p_month > date_trunc('month', now() AT TIME ZONE 'America/Santo_Domingo')::date
     OR p_category IS NULL OR p_category NOT IN ('hits','home_runs','rbi','average') THEN
    RAISE EXCEPTION 'SWL_MONTHLY_RANKING_INVALID_FILTER' USING ERRCODE = '22023';
  END IF;

  month_start := p_month::timestamp AT TIME ZONE 'America/Santo_Domingo';
  month_end := (p_month + interval '1 month') AT TIME ZONE 'America/Santo_Domingo';
  province_key := lower(swl_private.v59_ranking_province_label(p_province));
  IF p_province IS NOT NULL AND nullif(province_key, '') IS NULL THEN
    RAISE EXCEPTION 'SWL_MONTHLY_RANKING_INVALID_PROVINCE' USING ERRCODE = '22023';
  END IF;

  IF p_municipality IS NOT NULL AND NOT EXISTS (
    SELECT FROM swl_private.v59_team_municipalities c
    WHERE c.province = p_province AND c.municipality = p_municipality
  ) THEN
    RAISE EXCEPTION 'SWL_MONTHLY_RANKING_INVALID_MUNICIPALITY' USING ERRCODE = '22023';
  END IF;

  RETURN QUERY
  WITH totals AS (
    SELECT batting.player_id, sum(batting.h)::bigint AS hits,
           sum(batting.hr)::bigint AS home_runs,
           CASE WHEN count(batting.rbi) = count(*) THEN sum(batting.rbi)::bigint END AS rbi,
           sum(batting.ab)::bigint AS at_bats,
           sum(batting.ab + batting.bb + batting.sf)::bigint AS appearances,
           count(DISTINCT g.id) FILTER (WHERE batting.ab + batting.bb + batting.sf > 0) AS games
    FROM public.swl_live_games g
    CROSS JOIN LATERAL swl_private.game_batting(g.id, NULL::uuid) batting
    LEFT JOIN public.teams represented ON represented.id = batting.team_id
    WHERE g.status = 'OFFICIAL' AND g.created_at >= month_start AND g.created_at < month_end
      AND (p_province IS NULL OR
           lower(swl_private.v59_ranking_province_label(represented.province::text)) = province_key)
      AND (p_municipality IS NULL OR represented.municipality = p_municipality)
    GROUP BY batting.player_id
  ), eligible AS (
    SELECT t.*, concat_ws(' ', p.first_name, p.last_name) AS name,
           t.hits::numeric / nullif(t.at_bats, 0) AS average
    FROM totals t
    JOIN public.players p ON p.id = t.player_id
    WHERE swl_private.v59_fan_can_list(t.player_id)
  ), scored AS (
    SELECT e.*, CASE p_category
      WHEN 'hits' THEN e.hits::numeric
      WHEN 'home_runs' THEN e.home_runs::numeric
      WHEN 'rbi' THEN e.rbi::numeric
      WHEN 'average' THEN CASE WHEN e.appearances * 2 >= 5 * e.games THEN e.average END
    END AS score
    FROM eligible e
  )
  SELECT rank() OVER (ORDER BY s.score DESC), s.player_id, s.name,
         s.hits, s.home_runs, s.rbi, s.average, s.appearances, s.games
  FROM scored s
  WHERE s.score > 0
  ORDER BY s.score DESC,
           CASE WHEN p_category = 'average' THEN s.at_bats ELSE s.hits END DESC,
           s.name, s.player_id
  LIMIT 5;
END
$ranking$;

REVOKE ALL ON FUNCTION public.swl_v59_backoffice_monthly_batting(date,text,text,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_backoffice_monthly_batting(date,text,text,text)
  TO authenticated;
CREATE FUNCTION public.swl_v59_backoffice_ranking_locations()
RETURNS TABLE (province text, municipality text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $locations$
BEGIN
  PERFORM swl_private.pf_backoffice_require('sponsors');
  RETURN QUERY
    SELECT c.province, c.municipality
    FROM swl_private.v59_team_municipalities c
    ORDER BY c.province, c.municipality;
END
$locations$;
REVOKE ALL ON FUNCTION public.swl_v59_backoffice_ranking_locations()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_backoffice_ranking_locations() TO authenticated;
COMMIT;
