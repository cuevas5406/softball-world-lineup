BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE FUNCTION swl_private.v59_award_batting_ranking_scores(
  p_start date, p_period text, p_province text, p_municipality text
)
RETURNS TABLE (player_id uuid, place bigint, score numeric, stats jsonb)
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = ''
AS $scores$
 WITH credits AS MATERIALIZED (
   SELECT c.*, date_trunc('month', g.created_at AT TIME ZONE 'America/Santo_Domingo')::date AS month_start
   FROM swl_private.v59_award_batting_credits(p_start,p_period,p_province,p_municipality) c
   JOIN public.swl_live_games g ON g.id=c.game_id
 ), totals AS (
   SELECT c.player_id,c.month_start,
          count(DISTINCT c.game_id) FILTER (WHERE c.ab+c.bb+c.sf>0) AS games,
          sum(c.ab+c.bb+c.sf) AS appearances,sum(c.ab) AS at_bats,
          sum(c.h) AS hits,sum(c.hr) AS home_runs,
          CASE WHEN count(c.rbi)=count(*) THEN sum(c.rbi) END AS rbi
   FROM credits c
   GROUP BY GROUPING SETS ((c.player_id,c.month_start),(c.player_id))
 ), eligible AS (
   SELECT t.*,t.hits::numeric/t.at_bats AS average
   FROM totals t
   WHERE t.at_bats>0 AND t.games>0 AND t.appearances*2>=5*t.games
 ), observations AS (
   SELECT e.player_id,e.month_start,m.weighted_value,
          rank() OVER category AS category_place,
          count(*) OVER (PARTITION BY e.month_start,m.category,m.weighted_value) AS peers,
          count(*) OVER (PARTITION BY e.month_start,m.category) AS population
   FROM eligible e
   CROSS JOIN LATERAL (VALUES ('H',e.hits::numeric),('HR',e.home_runs::numeric),
     ('CI',e.rbi::numeric),('AVE',e.average)) m(category,weighted_value)
   WHERE e.rbi IS NOT NULL
   WINDOW category AS (PARTITION BY e.month_start,m.category ORDER BY m.weighted_value DESC)
 ), balances AS (
   SELECT o.player_id,o.month_start,avg(
     CASE WHEN o.population=1 THEN 100::numeric
          ELSE 100::numeric*(2*(o.population-o.category_place)-(o.peers-1))
               /(2*(o.population-1)) END
   ) AS points
   FROM observations o
   GROUP BY o.player_id,o.month_start
 ), active_months AS (
   SELECT count(DISTINCT month_start) AS total FROM balances
 ), annual_points AS (
   SELECT b.player_id,sum(b.points)/nullif(m.total,0) AS points
   FROM balances b CROSS JOIN active_months m
   WHERE b.month_start IS NOT NULL
   GROUP BY b.player_id,m.total
 ), candidates AS (
   SELECT e.*,b.points AS accumulated_points,
          CASE WHEN p_period='MONTH' THEN b.points ELSE a.points END AS result_points
   FROM eligible e
   LEFT JOIN balances b ON b.player_id=e.player_id AND b.month_start IS NULL
   LEFT JOIN annual_points a ON a.player_id=e.player_id
   WHERE e.month_start IS NULL
 ), ranked AS (
   SELECT c.player_id,rank() OVER (
     ORDER BY c.result_points DESC,
       CASE WHEN p_period='YEAR' THEN c.accumulated_points END DESC
   ) AS place
   FROM candidates c
   WHERE c.result_points IS NOT NULL AND c.accumulated_points IS NOT NULL
 )
 SELECT c.player_id,r.place,CASE WHEN r.place IS NOT NULL THEN c.result_points END,
        jsonb_build_object('games',c.games,'appearances',c.appearances,'hits',c.hits,
          'homeRuns',c.home_runs,'rbi',c.rbi,'average',c.average)
 FROM candidates c LEFT JOIN ranked r ON r.player_id=c.player_id
 ORDER BY r.place NULLS LAST,c.player_id;
$scores$;
REVOKE ALL ON FUNCTION swl_private.v59_award_batting_ranking_scores(date,text,text,text) FROM PUBLIC, anon, authenticated, service_role;

INSERT INTO swl_private.v59_award_publication_rules (award_kind,rules_version,official_approved)
VALUES ('BATTING','ranking-bateo-v2',false);

CREATE OR REPLACE FUNCTION swl_private.v59_publish_batting_award(
  p_publication_id uuid, p_start date, p_period text, p_province text, p_municipality text,
  p_state text, p_rules_version text
) RETURNS integer
LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $batting$
  WITH ranking_scores AS MATERIALIZED (
    SELECT s.* FROM swl_private.v59_award_batting_ranking_scores(
      p_start,p_period,p_province,p_municipality) s
    WHERE p_rules_version='ranking-bateo-v2'
  ), scores AS MATERIALIZED (
    SELECT s.* FROM swl_private.v59_award_batting_scores(p_start,p_period,p_province,p_municipality) s
    WHERE p_rules_version IS DISTINCT FROM 'ranking-bateo-v2'
  ), totals AS (
    SELECT c.player_id, sum(c.h) AS hits, sum(c.hr) AS home_runs, sum(c.rbi) AS rbi, sum(c.r) AS runs
    FROM swl_private.v59_award_batting_credits(p_start,p_period,p_province,p_municipality) c
    JOIN scores s ON s.player_id=c.player_id AND s.place IS NOT NULL
    GROUP BY c.player_id
  )
  SELECT CASE WHEN p_rules_version='ranking-bateo-v2' THEN (
    SELECT swl_private.v59_publish_award(
      p_publication_id,p_start,p_period,'BATTING',p_province,p_municipality,p_state,p_rules_version,
      count(*) FILTER (WHERE r.place IS NULL)::integer,
      coalesce(jsonb_agg(jsonb_build_object('playerId',r.player_id,'place',r.place,
        'score',r.score,'stats',r.stats) ORDER BY r.place,r.player_id)
        FILTER (WHERE r.place IS NOT NULL),'[]'::jsonb)
    ) FROM ranking_scores r
  ) ELSE swl_private.v59_publish_award(
    p_publication_id,p_start,p_period,'BATTING',p_province,p_municipality,p_state,p_rules_version,
    count(*) FILTER (WHERE s.place IS NULL)::integer,
    coalesce(jsonb_agg(jsonb_build_object('playerId',s.player_id,'place',s.place,'score',s.score,
      'stats',jsonb_build_object('games',s.games,'appearances',s.appearances,'hits',t.hits,
       'homeRuns',t.home_runs,'rbi',t.rbi,'runs',t.runs,'onBase',s.on_base,'slugging',s.slugging))
       ORDER BY s.place,s.player_id) FILTER (WHERE s.place IS NOT NULL),'[]'::jsonb)
  )
  END
  FROM scores s LEFT JOIN totals t ON t.player_id=s.player_id;
$batting$;
COMMIT;
