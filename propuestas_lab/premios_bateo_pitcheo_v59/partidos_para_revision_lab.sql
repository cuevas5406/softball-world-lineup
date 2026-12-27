-- Consulta propuesta de solo lectura para identificar los Box Scores a revisar.
-- Conserva la versión del partido para cotejar la misma anotación desde LAB.
WITH calendar AS (
  SELECT date_trunc('year',now() AT TIME ZONE 'America/Santo_Domingo')::date AS starts
), pending_batters AS MATERIALIZED (
  SELECT s.player_id
  FROM calendar y
  CROSS JOIN LATERAL swl_private.v59_award_batting_scores(y.starts,'YEAR') s
  WHERE s.coverage='STATS_PENDING'
), affected AS (
  SELECT c.game_id,c.team_id,
         count(*) FILTER (WHERE c.rbi IS NULL) AS batting_rows_missing_rbi,
         count(*) FILTER (WHERE c.r IS NULL) AS batting_rows_missing_runs
  FROM calendar y
  CROSS JOIN LATERAL swl_private.v59_award_batting_credits(y.starts,'YEAR') c
  JOIN pending_batters b ON b.player_id=c.player_id
  WHERE c.rbi IS NULL OR c.r IS NULL
  GROUP BY c.game_id,c.team_id
)
SELECT g.game_pin AS game_code,
       (g.created_at AT TIME ZONE 'America/Santo_Domingo')::date AS game_date,
       g.version AS box_score_version,
       CASE WHEN a.team_id=g.home_team_id THEN 'LOCAL'
            WHEN a.team_id=g.away_team_id THEN 'VISITANTE' END AS batting_side,
       CASE WHEN a.team_id=g.home_team_id THEN g.home_runs
            WHEN a.team_id=g.away_team_id THEN g.away_runs END AS official_team_runs,
       a.batting_rows_missing_rbi,a.batting_rows_missing_runs
FROM affected a
JOIN public.swl_live_games g ON g.id=a.game_id
WHERE g.status='OFFICIAL'
ORDER BY g.created_at,g.id,batting_side;
