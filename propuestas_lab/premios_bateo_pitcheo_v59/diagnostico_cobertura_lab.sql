-- Diagnóstico propuesto para Supabase LAB tras autorización.
-- El conteo de registros de pitcheo no certifica outs ni carreras limpias.
WITH calendar AS (
  SELECT now() AT TIME ZONE 'America/Santo_Domingo' AS local_now
), periods AS (
  SELECT 'MONTH'::text AS kind, date_trunc('month', local_now)::date AS starts,
         (date_trunc('month', local_now) + interval '1 month')::date AS ends
  FROM calendar
  UNION ALL
  SELECT 'YEAR', date_trunc('year', local_now)::date,
         (date_trunc('year', local_now) + interval '1 year')::date
  FROM calendar
), official AS MATERIALIZED (
  SELECT p.kind, g.id, g.version,
         (to_jsonb(g)->'swl_cl_capture_enabled' = 'true'::jsonb) AS cl_capture
  FROM periods p
  JOIN public.swl_live_games g ON g.status='OFFICIAL'
    AND g.created_at >= (p.starts::timestamp AT TIME ZONE 'America/Santo_Domingo')
    AND g.created_at < (p.ends::timestamp AT TIME ZONE 'America/Santo_Domingo')
), game_counts AS (
  SELECT o.kind, count(*) AS official_games,
         count(*) FILTER (WHERE o.cl_capture) AS games_cl_capture_enabled,
         count(*) FILTER (WHERE EXISTS (
           SELECT FROM public.swl_v56_pitching_events e
           WHERE e.game_id=o.id AND e.version<=o.version AND e.pitcher_id IS NOT NULL
         )) AS games_with_pitching_records
  FROM official o
  GROUP BY o.kind
), pitching_counts AS (
  SELECT o.kind, count(DISTINCT e.pitcher_id) AS listed_pitchers_with_records
  FROM official o
  JOIN public.swl_v56_pitching_events e ON e.game_id=o.id AND e.version<=o.version
  WHERE e.pitcher_id IS NOT NULL AND swl_private.v59_fan_can_list(e.pitcher_id)
  GROUP BY o.kind
)
SELECT p.kind AS period,p.starts AS period_start,
       coalesce(g.official_games,0) AS official_games,
       b.batters_scored,b.batters_stats_pending,b.batters_participation_pending,
       coalesce(g.games_with_pitching_records,0) AS games_with_pitching_records,
       coalesce(g.games_cl_capture_enabled,0) AS games_cl_capture_enabled,
       coalesce(pc.listed_pitchers_with_records,0) AS listed_pitchers_with_records
FROM periods p
LEFT JOIN game_counts g ON g.kind=p.kind
LEFT JOIN pitching_counts pc ON pc.kind=p.kind
CROSS JOIN LATERAL (
  SELECT count(*) FILTER (WHERE s.coverage='COMPLETE') AS batters_scored,
         count(*) FILTER (WHERE s.coverage='STATS_PENDING') AS batters_stats_pending,
         count(*) FILTER (WHERE s.coverage='PARTICIPATION_PENDING') AS batters_participation_pending
  FROM swl_private.v59_award_batting_scores(p.starts,p.kind) s
) b
ORDER BY p.kind;
