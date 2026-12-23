BEGIN;
SET LOCAL lock_timeout = '5s';

-- Candidato. Requiere autorización de ensayo o instalación.
DO $dependencies$
BEGIN
  IF to_regprocedure('swl_private.game_batting(uuid,uuid)') IS NULL
     OR to_regprocedure('swl_private.v59_fan_can_list(uuid)') IS NULL
  THEN
    RAISE EXCEPTION 'SWL_RANKING_DEPENDENCY_MISSING';
  END IF;
END;
$dependencies$;

CREATE FUNCTION public.swl_v59_player_rbi_leaders()
RETURNS TABLE (place bigint, name text, hits bigint, home_runs bigint, rbi bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $ranking$
  WITH period AS (
    SELECT date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') AS starts
    WHERE auth.uid() IS NOT NULL
  ), totals AS (
    SELECT batting.player_id, sum(batting.h)::bigint AS hits,
           sum(batting.hr)::bigint AS home_runs, sum(batting.rbi)::bigint AS rbi
    FROM period p
    JOIN public.swl_live_games g ON g.status = 'OFFICIAL'
      AND g.created_at >= (p.starts AT TIME ZONE 'America/Santo_Domingo')
      AND g.created_at < ((p.starts + interval '1 year') AT TIME ZONE 'America/Santo_Domingo')
    CROSS JOIN LATERAL swl_private.game_batting(g.id, NULL::uuid) batting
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

REVOKE ALL ON FUNCTION public.swl_v59_player_rbi_leaders()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_player_rbi_leaders() TO authenticated;
COMMIT;
