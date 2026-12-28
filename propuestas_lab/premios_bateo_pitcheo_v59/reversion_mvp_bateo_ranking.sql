BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE OR REPLACE FUNCTION swl_private.v59_publish_batting_award(
  p_publication_id uuid, p_start date, p_period text, p_province text, p_municipality text,
  p_state text, p_rules_version text
) RETURNS integer
LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $batting$
  WITH scores AS MATERIALIZED (
    SELECT s.* FROM swl_private.v59_award_batting_scores(p_start,p_period,p_province,p_municipality) s
  ), totals AS (
    SELECT c.player_id, sum(c.h) AS hits, sum(c.hr) AS home_runs, sum(c.rbi) AS rbi, sum(c.r) AS runs
    FROM swl_private.v59_award_batting_credits(p_start,p_period,p_province,p_municipality) c
    JOIN scores s ON s.player_id=c.player_id AND s.place IS NOT NULL
    GROUP BY c.player_id
  )
  SELECT swl_private.v59_publish_award(
    p_publication_id,p_start,p_period,'BATTING',p_province,p_municipality,p_state,p_rules_version,
    count(*) FILTER (WHERE s.place IS NULL)::integer,
    coalesce(jsonb_agg(jsonb_build_object('playerId',s.player_id,'place',s.place,'score',s.score,
      'stats',jsonb_build_object('games',s.games,'appearances',s.appearances,'hits',t.hits,
       'homeRuns',t.home_runs,'rbi',t.rbi,'runs',t.runs,'onBase',s.on_base,'slugging',s.slugging))
       ORDER BY s.place,s.player_id) FILTER (WHERE s.place IS NOT NULL),'[]'::jsonb)
  )
  FROM scores s LEFT JOIN totals t ON t.player_id=s.player_id;
$batting$;
DROP FUNCTION swl_private.v59_award_batting_ranking_scores(date,text,text,text);
DELETE FROM swl_private.v59_award_publication_rules
WHERE award_kind='BATTING' AND rules_version='ranking-bateo-v2' AND NOT official_approved
 AND NOT EXISTS (SELECT FROM swl_private.v59_award_revisions
                 WHERE award_kind='BATTING' AND rules_version='ranking-bateo-v2');
COMMIT;
