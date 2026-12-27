-- Diagnóstico propuesto para LAB. Devuelve conteos sin nombres ni identificadores.
WITH annual AS (
  SELECT date_trunc('year',now() AT TIME ZONE 'America/Santo_Domingo')::date AS starts
), batting AS MATERIALIZED (
  SELECT s.* FROM annual y
  CROSS JOIN LATERAL swl_private.v59_award_batting_scores(y.starts,'YEAR') s
  WHERE s.coverage='STATS_PENDING'
), batting_gaps AS (
  SELECT count(*) AS incomplete_batters,
         count(*) FILTER (WHERE on_base IS NULL) AS on_base_missing,
         count(*) FILTER (WHERE slugging IS NULL) AS slugging_missing,
         count(*) FILTER (WHERE rbi_per_appearance IS NULL) AS rbi_missing,
         count(*) FILTER (WHERE runs_per_appearance IS NULL) AS runs_missing,
         count(*) FILTER (WHERE rbi_per_appearance IS NULL AND runs_per_appearance IS NULL)
           AS rbi_and_runs_missing
  FROM batting
), affected_games AS (
  SELECT count(DISTINCT c.game_id) FILTER (WHERE c.rbi IS NULL) AS games_with_missing_rbi,
         count(DISTINCT c.game_id) FILTER (WHERE c.r IS NULL) AS games_with_missing_runs
  FROM annual y
  CROSS JOIN LATERAL swl_private.v59_award_batting_credits(y.starts,'YEAR') c
  JOIN batting b ON b.player_id=c.player_id
), pitching_game_flags AS (
  SELECT EXISTS (
    SELECT FROM public.swl_v56_pitching_events p
    WHERE p.game_id=g.id AND p.version<=g.version AND p.pitcher_id IS NOT NULL
  ) AS has_pitching,
  coalesce(to_jsonb(g)->'swl_cl_capture_enabled'='true'::jsonb,false) AS cl_capture
  FROM annual y
  JOIN public.swl_live_games g ON g.status='OFFICIAL'
    AND g.created_at >= (y.starts::timestamp AT TIME ZONE 'America/Santo_Domingo')
    AND g.created_at < ((y.starts + interval '1 year') AT TIME ZONE 'America/Santo_Domingo')
), pitching_coverage AS (
  SELECT count(*) FILTER (WHERE NOT has_pitching) AS games_without_pitching,
         count(*) FILTER (WHERE has_pitching AND NOT cl_capture) AS pitching_with_cl_capture_disabled,
         count(*) FILTER (WHERE has_pitching AND cl_capture) AS pitching_with_cl_capture_enabled
  FROM pitching_game_flags
)
SELECT y.starts AS period_start,b.*,a.*,p.*
FROM annual y CROSS JOIN batting_gaps b CROSS JOIN affected_games a CROSS JOIN pitching_coverage p;
