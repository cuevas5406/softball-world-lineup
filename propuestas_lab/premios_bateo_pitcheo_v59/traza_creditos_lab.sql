-- Consulta propuesta de solo lectura para tres Box Scores de LAB.
-- Las señales por jugada orientan la revisión. La atribución del Box Score
-- sigue siendo la fuente para mostrar estadísticas oficiales.
WITH requested (code, expected_version) AS (
  VALUES ('SWL-095994',109),('SWL-929159',48),('SWL-512231',64)
), games AS MATERIALIZED (
  SELECT r.code,r.expected_version,g.id,g.version,g.status,
         g.home_team_id,g.away_team_id,g.home_runs,g.away_runs
  FROM requested r LEFT JOIN public.swl_live_games g ON g.game_pin=r.code
), eligible AS MATERIALIZED (
  SELECT * FROM games WHERE status='OFFICIAL' AND version=expected_version
), active AS (
  SELECT g.id AS game_id,e.version,e.inning,e.event_type,e.batting_team_id,e.event_data
  FROM eligible g
  JOIN public.swl_game_events e ON e.game_id=g.id AND e.version<=g.version
  WHERE NOT EXISTS (
    SELECT FROM public.swl_game_events u
    WHERE u.game_id=g.id AND u.version<=g.version AND u.event_type='UNDO_OUT'
      AND u.event_data->>'reverts_version'=e.version::text
  )
), evidence AS (
  SELECT a.game_id,a.version,a.inning,a.event_type,a.batting_team_id,
    CASE WHEN a.event_data->>'runs' ~ '^[0-9]{1,3}$'
      THEN (a.event_data->>'runs')::integer END AS recorded_runs,
    a.event_data->>'plate_appearance_completed'='true' AS terminal,
    CASE WHEN jsonb_typeof(a.event_data->'rbi')='number'
       AND a.event_data->>'rbi' ~ '^[0-4]$' THEN (a.event_data->>'rbi')::integer END AS rbi,
    CASE WHEN jsonb_typeof(a.event_data->'rbis')='number'
       AND a.event_data->>'rbis' ~ '^[0-4]$' THEN (a.event_data->>'rbis')::integer END AS legacy_rbi,
    (SELECT count(DISTINCT s.value) FROM jsonb_array_elements_text(
      CASE WHEN jsonb_typeof(a.event_data->'scoring_player_ids')='array'
        THEN a.event_data->'scoring_player_ids' ELSE '[]'::jsonb END
    ) s WHERE EXISTS (SELECT FROM public.players p WHERE p.id::text=s.value)) AS recorded_scorers
  FROM active a
), findings AS (
  SELECT e.*,
    array_remove(ARRAY[
      CASE WHEN e.recorded_runs>0 AND e.recorded_scorers<>e.recorded_runs
        THEN 'ANOTADAS_SIN_ATRIBUCION_COMPLETA' END,
      CASE WHEN e.event_type IN ('HIT','SACRIFICE_FLY','COMPOUND_OUT')
               OR (e.event_type='BALL' AND (e.terminal OR e.recorded_runs>0))
        THEN CASE WHEN e.rbi IS NOT NULL AND e.legacy_rbi IS NOT NULL AND e.rbi<>e.legacy_rbi
                    THEN 'CREDITOS_CI_CONTRADICTORIOS'
                  WHEN e.rbi IS NULL AND e.legacy_rbi IS NULL AND e.recorded_runs IS DISTINCT FROM 0
                    THEN 'CI_SIN_CONFIRMAR' END END,
      CASE WHEN e.event_type IN ('BASE_APPEAL','UNDO_APPEAL')
        THEN 'COTEJAR_APELACION_CON_BOX_SCORE' END
    ],NULL) AS reasons
  FROM evidence e
), scoreboard AS (
  SELECT g.id AS game_id,s.side,s.runs,
         count(b.player_id) AS batting_rows,
         count(b.player_id) FILTER (WHERE b.r IS NULL) AS rows_without_runs,
         count(b.player_id) FILTER (WHERE b.rbi IS NULL) AS rows_without_rbi
  FROM eligible g CROSS JOIN LATERAL (
    VALUES ('LOCAL',g.home_team_id,g.home_runs),('VISITANTE',g.away_team_id,g.away_runs)
  ) s(side,team_id,runs)
  LEFT JOIN LATERAL swl_private.game_batting(g.id,NULL::uuid) b ON b.team_id=s.team_id
  GROUP BY g.id,s.side,s.runs
)
SELECT g.code,g.expected_version,g.version AS current_version,
  CASE WHEN g.id IS NULL THEN 'PARTIDO_NO_DISPONIBLE'
       WHEN g.status<>'OFFICIAL' THEN 'PARTIDO_NO_OFICIAL'
       WHEN g.version IS DISTINCT FROM g.expected_version THEN 'VERSION_CAMBIO'
       ELSE 'LISTO_PARA_COTEJO' END AS review_status,
  coalesce((SELECT jsonb_agg(jsonb_build_object(
    'lado',s.side,'carrerasOficiales',s.runs,'registrosBateo',s.batting_rows,
    'registrosSinCA',s.rows_without_runs,'registrosSinCI',s.rows_without_rbi
  ) ORDER BY s.side) FROM scoreboard s WHERE s.game_id=g.id),'[]'::jsonb) AS box_score,
  coalesce((SELECT jsonb_agg(jsonb_build_object(
    'version',f.version,'entrada',f.inning,'jugada',f.event_type,
    'lado',CASE WHEN f.batting_team_id=g.home_team_id THEN 'LOCAL'
                WHEN f.batting_team_id=g.away_team_id THEN 'VISITANTE' END,
    'carrerasRegistradas',f.recorded_runs,'anotadoresRegistrados',f.recorded_scorers,
    'senales',f.reasons
  ) ORDER BY f.version) FROM findings f
  WHERE f.game_id=g.id AND cardinality(f.reasons)>0),'[]'::jsonb) AS plays_to_review
FROM games g ORDER BY g.code;
