BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE FUNCTION public.swl_v59_player_hits_by_province(p_province text)
RETURNS TABLE (place bigint, name text, hits bigint, home_runs bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $ranking$
  WITH period AS (
    SELECT date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') AS starts
    WHERE auth.uid() IS NOT NULL AND nullif(btrim(p_province), '') IS NOT NULL
  ), totals AS (
    SELECT batting.player_id, sum(batting.h)::bigint AS hits,
           sum(batting.hr)::bigint AS home_runs
    FROM period p
    JOIN public.swl_live_games g ON g.status = 'OFFICIAL'
      AND g.created_at >= (p.starts AT TIME ZONE 'America/Santo_Domingo')
      AND g.created_at < ((p.starts + interval '1 year') AT TIME ZONE 'America/Santo_Domingo')
    CROSS JOIN LATERAL swl_private.game_batting(g.id, NULL::uuid) batting
    JOIN public.teams represented ON represented.id = batting.team_id
      AND lower(swl_private.v59_ranking_province_label(represented.province::text)) =
          lower(swl_private.v59_ranking_province_label(p_province))
    WHERE batting.h > 0
    GROUP BY batting.player_id
  ), listed AS (
    SELECT t.player_id, concat_ws(' ', p.first_name, p.last_name) AS name,
           t.hits, t.home_runs
    FROM totals t
    JOIN public.players p ON p.id = t.player_id
    WHERE swl_private.v59_fan_can_list(t.player_id)
  )
  SELECT rank() OVER (ORDER BY l.hits DESC), l.name, l.hits, l.home_runs
  FROM listed l
  ORDER BY l.hits DESC, l.home_runs DESC, l.name, l.player_id
  LIMIT 20;
$ranking$;

REVOKE ALL ON FUNCTION public.swl_v59_player_hits_by_province(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_player_hits_by_province(text) TO authenticated;

CREATE FUNCTION public.swl_v59_player_home_runs_by_province(p_province text)
RETURNS TABLE (place bigint, name text, hits bigint, home_runs bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $ranking$
  WITH period AS (
    SELECT date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') AS starts
    WHERE auth.uid() IS NOT NULL AND nullif(btrim(p_province), '') IS NOT NULL
  ), totals AS (
    SELECT batting.player_id, sum(batting.h)::bigint AS hits,
           sum(batting.hr)::bigint AS home_runs
    FROM period p
    JOIN public.swl_live_games g ON g.status = 'OFFICIAL'
      AND g.created_at >= (p.starts AT TIME ZONE 'America/Santo_Domingo')
      AND g.created_at < ((p.starts + interval '1 year') AT TIME ZONE 'America/Santo_Domingo')
    CROSS JOIN LATERAL swl_private.game_batting(g.id, NULL::uuid) batting
    JOIN public.teams represented ON represented.id = batting.team_id
      AND lower(swl_private.v59_ranking_province_label(represented.province::text)) =
          lower(swl_private.v59_ranking_province_label(p_province))
    GROUP BY batting.player_id
    HAVING sum(batting.hr) > 0
  ), listed AS (
    SELECT t.player_id, concat_ws(' ', p.first_name, p.last_name) AS name,
           t.hits, t.home_runs
    FROM totals t
    JOIN public.players p ON p.id = t.player_id
    WHERE swl_private.v59_fan_can_list(t.player_id)
  )
  SELECT rank() OVER (ORDER BY l.home_runs DESC), l.name, l.hits, l.home_runs
  FROM listed l
  ORDER BY l.home_runs DESC, l.hits DESC, l.name, l.player_id
  LIMIT 20;
$ranking$;

REVOKE ALL ON FUNCTION public.swl_v59_player_home_runs_by_province(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_player_home_runs_by_province(text) TO authenticated;

CREATE FUNCTION public.swl_v59_player_rbi_by_province(p_province text)
RETURNS TABLE (place bigint, name text, hits bigint, home_runs bigint, rbi bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $ranking$
  WITH period AS (
    SELECT date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') AS starts
    WHERE auth.uid() IS NOT NULL AND nullif(btrim(p_province), '') IS NOT NULL
  ), totals AS (
    SELECT batting.player_id, sum(batting.h)::bigint AS hits,
           sum(batting.hr)::bigint AS home_runs, sum(batting.rbi)::bigint AS rbi
    FROM period p
    JOIN public.swl_live_games g ON g.status = 'OFFICIAL'
      AND g.created_at >= (p.starts AT TIME ZONE 'America/Santo_Domingo')
      AND g.created_at < ((p.starts + interval '1 year') AT TIME ZONE 'America/Santo_Domingo')
    CROSS JOIN LATERAL swl_private.game_batting(g.id, NULL::uuid) batting
    JOIN public.teams represented ON represented.id = batting.team_id
      AND lower(swl_private.v59_ranking_province_label(represented.province::text)) =
          lower(swl_private.v59_ranking_province_label(p_province))
    GROUP BY batting.player_id
    HAVING count(batting.rbi) = count(*) AND sum(batting.rbi) > 0
  ), listed AS (
    SELECT t.player_id, concat_ws(' ', p.first_name, p.last_name) AS name,
           t.hits, t.home_runs, t.rbi
    FROM totals t
    JOIN public.players p ON p.id = t.player_id
    WHERE swl_private.v59_fan_can_list(t.player_id)
  )
  SELECT rank() OVER (ORDER BY l.rbi DESC), l.name, l.hits, l.home_runs, l.rbi
  FROM listed l
  ORDER BY l.rbi DESC, l.hits DESC, l.name, l.player_id
  LIMIT 20;
$ranking$;

REVOKE ALL ON FUNCTION public.swl_v59_player_rbi_by_province(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_player_rbi_by_province(text) TO authenticated;
COMMIT;
