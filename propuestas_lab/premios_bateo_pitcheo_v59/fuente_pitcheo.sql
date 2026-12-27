BEGIN;
SET LOCAL lock_timeout = '5s';

-- Lectura del operador LAB. Requiere una sesión autorizada y una ejecución
-- interna. El contrato no expone las jugadas ni la evidencia a roles de API.
CREATE FUNCTION swl_private.v59_award_pitching_page(
  p_start date, p_period text,
  p_before_date timestamptz DEFAULT NULL, p_before_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path = ''
AS $page$
DECLARE
  period_length interval;
  start_at timestamptz;
  end_at timestamptz;
  payload jsonb;
BEGIN
  PERFORM swl_private.pf_backoffice_require('sponsors');
  period_length := CASE p_period WHEN 'MONTH' THEN interval '1 month'
                    WHEN 'YEAR' THEN interval '1 year' END;
  IF p_start IS NULL OR NOT isfinite(p_start) OR period_length IS NULL
     OR extract(day FROM p_start) <> 1
     OR (p_period = 'YEAR' AND extract(month FROM p_start) <> 1)
     OR p_start > (now() AT TIME ZONE 'America/Santo_Domingo')::date
     OR (p_before_date IS NULL) <> (p_before_id IS NULL) THEN
    RAISE EXCEPTION 'SWL_AWARD_PITCHING_INVALID_PERIOD_OR_CURSOR' USING ERRCODE = '22023';
  END IF;

  start_at := p_start::timestamp AT TIME ZONE 'America/Santo_Domingo';
  end_at := (p_start + period_length) AT TIME ZONE 'America/Santo_Domingo';
  IF p_before_date IS NOT NULL AND (p_before_date < start_at OR p_before_date >= end_at) THEN
    RAISE EXCEPTION 'SWL_AWARD_PITCHING_INVALID_CURSOR' USING ERRCODE = '22023';
  END IF;

  WITH page AS MATERIALIZED (
    SELECT g.id,g.version,g.created_at,g.home_team_id,g.away_team_id,
           to_jsonb(g)->'swl_cl_capture_enabled' = 'true'::jsonb AS capture
    FROM public.swl_live_games g
    WHERE g.status = 'OFFICIAL' AND g.created_at >= start_at AND g.created_at < end_at
      AND (p_before_date IS NULL OR (g.created_at,g.id) < (p_before_date,p_before_id))
    ORDER BY g.created_at DESC,g.id DESC
    LIMIT 6
  ), selected AS MATERIALIZED (
    SELECT * FROM page ORDER BY created_at DESC,id DESC LIMIT 5
  ), sources AS MATERIALIZED (
    SELECT s.id,s.version,s.created_at,public.swl_v59_spectator_box_source(s.id) - 'players' ||
           jsonb_build_object('evidence',CASE WHEN s.capture
             THEN public.swl_v57_cl_box_evidence(s.id,s.version) ELSE '[]'::jsonb END) AS source
    FROM selected s
  ), team_ids AS (
    SELECT home_team_id AS id FROM selected UNION SELECT away_team_id FROM selected
  ), pitcher_ids AS (
    SELECT p.pitcher_id AS id FROM selected s
    JOIN public.swl_v56_pitching_events p ON p.game_id = s.id AND p.version <= s.version
    UNION
    SELECT l.pitcher_id FROM selected s JOIN public.swl_game_lineups l ON l.game_id = s.id
    UNION
    SELECT x.id FROM selected s
    JOIN public.swl_v56_pitcher_changes c ON c.game_id = s.id AND c.version <= s.version
    CROSS JOIN LATERAL (VALUES (c.old_pitcher_id), (c.new_pitcher_id)) x(id)
  )
  SELECT CASE WHEN EXISTS (SELECT FROM sources x WHERE x.source IS NULL
    OR x.source->'game'->>'id' IS DISTINCT FROM x.id::text
    OR x.source->'game'->>'version' IS DISTINCT FROM x.version::text
    OR x.source->'game'->>'status' IS DISTINCT FROM 'OFFICIAL'
    OR jsonb_typeof(x.source->'events') IS DISTINCT FROM 'array'
    OR jsonb_typeof(x.source->'pitches') IS DISTINCT FROM 'array'
    OR jsonb_typeof(x.source->'changes') IS DISTINCT FROM 'array'
    OR jsonb_typeof(x.source->'lineups') IS DISTINCT FROM 'array'
    OR jsonb_typeof(x.source->'evidence') IS DISTINCT FROM 'array')
  THEN NULL ELSE jsonb_build_object(
    'games',coalesce((SELECT jsonb_agg(x.source ORDER BY x.created_at DESC,x.id DESC)
                     FROM sources x),'[]'::jsonb),
    'teams',coalesce((SELECT jsonb_agg(jsonb_build_object('id',t.id,
      'province',swl_private.v59_ranking_province_label(t.province::text),
      'municipality',t.municipality) ORDER BY t.id)
      FROM team_ids i JOIN public.teams t ON t.id=i.id),'[]'::jsonb),
    'certifiedPlayerIds',coalesce((SELECT jsonb_agg(p.id ORDER BY p.id) FROM pitcher_ids p
      WHERE p.id IS NOT NULL AND swl_private.v59_fan_can_list(p.id)),'[]'::jsonb),
    'next',CASE WHEN (SELECT count(*) FROM page)>5 THEN
      (SELECT jsonb_build_object('date',s.created_at,'id',s.id)
       FROM selected s ORDER BY s.created_at,s.id LIMIT 1) ELSE NULL END
  ) END INTO payload;

  IF payload IS NULL THEN
    RAISE EXCEPTION 'SWL_AWARD_PITCHING_INCOMPLETE_SOURCE';
  END IF;
  RETURN payload;
END
$page$;

REVOKE ALL ON FUNCTION swl_private.v59_award_pitching_page(date,text,timestamptz,uuid)
FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
