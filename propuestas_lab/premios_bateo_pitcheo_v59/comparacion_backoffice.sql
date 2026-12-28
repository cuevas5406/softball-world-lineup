BEGIN;
SET LOCAL lock_timeout = '5s';

-- Comparación administrativa. Las cifras provienen de los partidos oficiales.
CREATE FUNCTION public.swl_v59_backoffice_award_comparison(
  p_start date, p_period text, p_award text,
  p_province text DEFAULT NULL, p_municipality text DEFAULT NULL
)
RETURNS TABLE (name text, stats jsonb)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $comparison$
DECLARE
  start_at timestamptz;
  end_at timestamptz;
  period_length interval;
  province_key text;
BEGIN
  PERFORM swl_private.pf_backoffice_require('sponsors');

  period_length := CASE p_period WHEN 'MONTH' THEN interval '1 month'
                                 WHEN 'YEAR' THEN interval '1 year' END;
  IF p_start IS NULL OR NOT isfinite(p_start) OR period_length IS NULL
     OR extract(day FROM p_start) <> 1
     OR (p_period = 'YEAR' AND extract(month FROM p_start) <> 1)
     OR p_start > (now() AT TIME ZONE 'America/Santo_Domingo')::date
     OR p_award IS NULL OR p_award NOT IN ('BATTING', 'PITCHING') THEN
    RAISE EXCEPTION 'SWL_AWARD_COMPARISON_INVALID_FILTER' USING ERRCODE = '22023';
  END IF;

  province_key := lower(swl_private.v59_ranking_province_label(p_province));
  IF (p_province IS NOT NULL OR p_municipality IS NOT NULL) AND NOT EXISTS (
    SELECT FROM swl_private.v59_team_municipalities c
    WHERE lower(swl_private.v59_ranking_province_label(c.province)) = province_key
      AND (p_municipality IS NULL OR c.municipality = p_municipality)
  ) THEN
    RAISE EXCEPTION 'SWL_AWARD_COMPARISON_INVALID_LOCATION' USING ERRCODE = '22023';
  END IF;

  IF p_award = 'BATTING' THEN
    RETURN QUERY
      SELECT concat_ws(' ', p.first_name, p.last_name),
             jsonb_build_object(
               'games', count(DISTINCT c.game_id) FILTER (WHERE c.ab + c.bb + c.sf > 0),
               'hits', CASE WHEN count(c.h) = count(*) THEN sum(c.h) END,
               'homeRuns', CASE WHEN count(c.hr) = count(*) THEN sum(c.hr) END,
               'average', CASE WHEN count(c.h + c.ab) = count(*)
                 THEN sum(c.h)::numeric / nullif(sum(c.ab), 0) END,
               'onBase', CASE WHEN count(c.h + c.bb + c.ab + c.sf) = count(*)
                 THEN sum(c.h + c.bb)::numeric / nullif(sum(c.ab + c.bb + c.sf), 0) END,
               'slugging', CASE WHEN count(c.h + c.doubles + c.triples + c.hr + c.ab) = count(*)
                 THEN sum(c.h + c.doubles + 2 * c.triples + 3 * c.hr)::numeric / nullif(sum(c.ab), 0) END,
               'runs', CASE WHEN count(c.r) = count(*) THEN sum(c.r) END,
               'rbi', CASE WHEN count(c.rbi) = count(*) THEN sum(c.rbi) END
             )
      FROM swl_private.v59_award_batting_credits(p_start,p_period,p_province,p_municipality) c
      JOIN public.players p ON p.id = c.player_id
      GROUP BY p.id,p.first_name,p.last_name
      HAVING bool_or(c.ab + c.bb + c.sf > 0 OR c.r > 0)
      ORDER BY p.last_name,p.first_name,p.id;
    RETURN;
  END IF;

  start_at := p_start::timestamp AT TIME ZONE 'America/Santo_Domingo';
  end_at := (p_start + period_length) AT TIME ZONE 'America/Santo_Domingo';
  RETURN QUERY
    SELECT concat_ws(' ', p.first_name, p.last_name),
           jsonb_build_object(
             'games', count(DISTINCT g.id),
             'outs', CASE WHEN count(c.outs) = count(*) THEN sum(c.outs) END,
             'hitsAllowed', CASE WHEN count(c.h) = count(*) THEN sum(c.h) END,
             'walks', CASE WHEN count(c.bb) = count(*) THEN sum(c.bb) END,
             'strikeouts', CASE WHEN count(c.k) = count(*) THEN sum(c.k) END
           )
    FROM public.swl_live_games g
    CROSS JOIN LATERAL swl_private.game_pitching(g.id,NULL::uuid) c
    JOIN public.players p ON p.id = c.player_id
    LEFT JOIN public.teams t ON t.id = c.team_id
    WHERE g.status = 'OFFICIAL' AND g.created_at >= start_at AND g.created_at < end_at
      AND swl_private.v59_fan_can_list(c.player_id)
      AND (p_province IS NULL OR lower(swl_private.v59_ranking_province_label(t.province::text)) = province_key)
      AND (p_municipality IS NULL OR t.municipality = p_municipality)
    GROUP BY p.id,p.first_name,p.last_name
    ORDER BY p.last_name,p.first_name,p.id;
END
$comparison$;

REVOKE ALL ON FUNCTION public.swl_v59_backoffice_award_comparison(date,text,text,text,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_backoffice_award_comparison(date,text,text,text,text)
  TO authenticated;
COMMIT;
