BEGIN;
SET LOCAL lock_timeout='5s';

CREATE FUNCTION swl_private.v59_live_batting_scores_by_sector(
  p_start date, p_period text, p_province text, p_municipality text, p_sector text
)
RETURNS TABLE (player_id uuid, place bigint, score numeric, stats jsonb)
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = ''
AS $scores$
 WITH credits AS MATERIALIZED (
   SELECT c.*, date_trunc('month', g.created_at AT TIME ZONE 'America/Santo_Domingo')::date AS month_start
   FROM swl_private.v59_award_batting_credits(p_start,p_period,p_province,p_municipality) c
   JOIN public.swl_live_games g ON g.id=c.game_id
   WHERE p_sector IS NULL OR EXISTS (
     SELECT FROM swl_private.v59_current_ranking_sectors s
     WHERE s.team_id=c.team_id AND s.sector_key=p_sector)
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
REVOKE ALL ON FUNCTION swl_private.v59_live_batting_scores_by_sector(date,text,text,text,text) FROM PUBLIC, anon, authenticated, service_role;


-- Live ranking is not an award publication. Reuse approved credit/score rules,
-- which read only official games, and compute positions per selected territory.
CREATE FUNCTION public.swl_v59_live_batting_top(
 p_start date,p_period text,p_province text DEFAULT NULL,p_municipality text DEFAULT NULL,p_limit integer DEFAULT 100,p_sector text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE payload jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SWL_AWARD_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 IF p_sector IS NOT NULL AND (p_province IS NULL OR p_municipality IS NULL OR
   NOT EXISTS(SELECT FROM public.swl_v59_ranking_sectors(p_province,p_municipality) s WHERE s.sector_key=p_sector)) THEN
   RAISE EXCEPTION 'SWL_RANKING_INVALID_SECTOR' USING ERRCODE='22023'; END IF;
 IF p_limit IS NULL OR p_limit NOT IN (5,10,20,50,100) THEN
   RAISE EXCEPTION 'SWL_RANKING_INVALID_LIMIT' USING ERRCODE='22023';
 END IF;
 SELECT jsonb_build_object('state','LIVE','revision',0,'periodStart',p_start,'period',p_period,
   'positions',coalesce(jsonb_agg(jsonb_build_object(
     'place',s.place,'score',s.score,'playerId',s.player_id,
     'name',concat_ws(' ',p.first_name,p.last_name),'photoUrl',profile.photo_url,
     'stats',s.stats) ORDER BY s.place,s.player_id),'[]'::jsonb))
 INTO payload
 FROM swl_private.v59_live_batting_scores_by_sector(p_start,p_period,p_province,p_municipality,p_sector) s
 JOIN public.players p ON p.id=s.player_id
 LEFT JOIN LATERAL public.swl_v59_fan_players(p_player_id=>s.player_id,p_limit=>1) profile ON true
 WHERE s.place BETWEEN 1 AND p_limit AND s.score IS NOT NULL
   AND swl_private.v59_fan_can_list(s.player_id);
 RETURN payload;
END $$;
REVOKE ALL ON FUNCTION public.swl_v59_live_batting_top(date,text,text,text,integer,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_live_batting_top(date,text,text,text,integer,text) TO authenticated;
COMMIT;
