BEGIN;
SET LOCAL lock_timeout = '5s';

-- Cálculo candidato. La interfaz pública y el cierre oficial son etapas separadas.
CREATE FUNCTION swl_private.v59_award_batting_scores(
  p_start date, p_period text, p_province text DEFAULT NULL,
  p_municipality text DEFAULT NULL
)
RETURNS TABLE (
  player_id uuid, place bigint, score numeric, coverage text,
  games bigint, appearances numeric, on_base numeric, slugging numeric,
  rbi_per_appearance numeric, runs_per_appearance numeric
)
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = ''
AS $scores$
  WITH totals AS (
    SELECT c.player_id,
           count(DISTINCT c.game_id) FILTER (WHERE c.ab + c.bb + c.sf > 0) AS games,
           CASE WHEN count(c.ab + c.bb + c.sf) = count(*) THEN sum(c.ab + c.bb + c.sf) END AS appearances,
           CASE WHEN count(c.h + c.bb) = count(*) THEN sum(c.h + c.bb) END AS reached,
           CASE WHEN count(c.h + c.doubles + c.triples + c.hr) = count(*)
                THEN sum(c.h + c.doubles + 2 * c.triples + 3 * c.hr) END AS total_bases,
           sum(c.ab) AS at_bats,
           CASE WHEN count(c.rbi) = count(*) THEN sum(c.rbi) END AS rbi,
           CASE WHEN count(c.r) = count(*) THEN sum(c.r) END AS runs
    FROM swl_private.v59_award_batting_credits(p_start,p_period,p_province,p_municipality) c
    GROUP BY c.player_id
  ), measures AS (
    SELECT t.player_id, t.games, t.appearances, t.reached / nullif(t.appearances, 0) AS on_base,
           t.total_bases / nullif(t.at_bats, 0) AS slugging,
           t.rbi / nullif(t.appearances, 0) AS rbi_per_appearance,
           t.runs / nullif(t.appearances, 0) AS runs_per_appearance
    FROM totals t
    WHERE t.appearances IS NULL OR (t.games >= 3 AND t.appearances * 2 >= 5 * t.games)
  ), complete AS (
    SELECT m.* FROM measures m
    WHERE m.on_base IS NOT NULL AND m.slugging IS NOT NULL
      AND m.rbi_per_appearance IS NOT NULL AND m.runs_per_appearance IS NOT NULL
  ), observations AS (
    SELECT c.player_id, v.metric, v.value, v.weight,
           rank() OVER (PARTITION BY v.metric ORDER BY v.value DESC) AS position,
           count(*) OVER (PARTITION BY v.metric, v.value) AS peers,
           count(*) OVER (PARTITION BY v.metric) AS population
    FROM complete c
    CROSS JOIN LATERAL (VALUES ('on_base',c.on_base,30), ('slugging',c.slugging,30),
      ('rbi',c.rbi_per_appearance,20), ('runs',c.runs_per_appearance,20)
    ) v(metric,value,weight)
  ), weighted AS (
    SELECT o.player_id, max(o.population) AS population,
      sum(o.weight * CASE WHEN o.population = 1 THEN 2
        ELSE 2 * (o.population - o.position) - (o.peers - 1) END) AS numerator
    FROM observations o
    GROUP BY o.player_id
  ), placed AS (
    SELECT w.player_id,
           rank() OVER (ORDER BY w.numerator DESC,c.on_base DESC,c.slugging DESC,c.appearances DESC) AS place,
           w.numerator / (2 * greatest(1, w.population - 1)) AS score
    FROM weighted w JOIN complete c ON c.player_id = w.player_id
  )
  SELECT m.player_id, p.place, p.score,
         CASE WHEN m.appearances IS NULL THEN 'PARTICIPATION_PENDING'
              WHEN p.place IS NULL THEN 'STATS_PENDING' ELSE 'COMPLETE' END,
         m.games, m.appearances, m.on_base, m.slugging, m.rbi_per_appearance, m.runs_per_appearance
  FROM measures m LEFT JOIN placed p ON p.player_id = m.player_id
  ORDER BY p.place NULLS LAST, m.player_id;
$scores$;

REVOKE ALL ON FUNCTION swl_private.v59_award_batting_scores(date,text,text,text)
FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
