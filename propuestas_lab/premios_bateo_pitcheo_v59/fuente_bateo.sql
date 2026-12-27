BEGIN;
SET LOCAL lock_timeout = '5s';

-- Fuente interna de la propuesta de premios. Reutiliza los créditos del Box Score.
CREATE FUNCTION swl_private.v59_award_batting_credits(
  p_start date, p_period text, p_province text DEFAULT NULL,
  p_municipality text DEFAULT NULL
)
RETURNS TABLE (
  game_id uuid, player_id uuid, team_id uuid, status text,
  ab bigint, h bigint, doubles bigint, triples bigint, hr bigint,
  bb bigint, sf bigint, rbi bigint, r bigint
)
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path = ''
AS $credits$
DECLARE
  start_at timestamptz;
  end_at timestamptz;
  period_length interval;
  province_key text;
BEGIN
  period_length := CASE p_period WHEN 'MONTH' THEN interval '1 month'
                    WHEN 'YEAR' THEN interval '1 year' END;
  IF p_start IS NULL OR NOT isfinite(p_start) OR period_length IS NULL
     OR extract(day FROM p_start) <> 1
     OR (p_period = 'YEAR' AND extract(month FROM p_start) <> 1)
     OR p_start > (now() AT TIME ZONE 'America/Santo_Domingo')::date THEN
    RAISE EXCEPTION 'SWL_AWARD_INVALID_PERIOD' USING ERRCODE = '22023';
  END IF;

  province_key := lower(swl_private.v59_ranking_province_label(p_province));
  IF (p_province IS NOT NULL OR p_municipality IS NOT NULL) AND NOT EXISTS (
    SELECT FROM swl_private.v59_team_municipalities c
    WHERE lower(swl_private.v59_ranking_province_label(c.province)) = province_key
      AND (p_municipality IS NULL OR c.municipality = p_municipality)
  ) THEN
    RAISE EXCEPTION 'SWL_AWARD_INVALID_LOCATION' USING ERRCODE = '22023';
  END IF;

  -- Misma fecha de referencia que usa el Top 5 mensual de LAB.
  start_at := p_start::timestamp AT TIME ZONE 'America/Santo_Domingo';
  end_at := (p_start + period_length) AT TIME ZONE 'America/Santo_Domingo';

  RETURN QUERY
    SELECT g.id, b.player_id, b.team_id, g.status::text,
           b.ab, b.h, b.doubles, b.triples, b.hr, b.bb, b.sf, b.rbi, b.r
    FROM public.swl_live_games g
    CROSS JOIN LATERAL swl_private.game_batting(g.id, NULL::uuid) b
    LEFT JOIN public.teams t ON t.id = b.team_id
    WHERE g.status = 'OFFICIAL' AND g.created_at >= start_at AND g.created_at < end_at
      AND (p_province IS NULL OR
           lower(swl_private.v59_ranking_province_label(t.province::text)) = province_key)
      AND (p_municipality IS NULL OR t.municipality = p_municipality)
      AND swl_private.v59_fan_can_list(b.player_id);
END
$credits$;

REVOKE ALL ON FUNCTION swl_private.v59_award_batting_credits(date,text,text,text)
FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
