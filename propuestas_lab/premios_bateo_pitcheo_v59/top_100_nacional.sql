BEGIN;

CREATE FUNCTION public.swl_v59_national_top_100(
  p_start date, p_award text
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $standings$
DECLARE
  payload jsonb;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'SWL_AWARD_AUTH_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_start IS NULL OR NOT isfinite(p_start) OR extract(day FROM p_start) <> 1
     OR extract(month FROM p_start) <> 1
     OR p_award IS NULL OR p_award NOT IN ('BATTING','PITCHING') THEN
    RAISE EXCEPTION 'SWL_AWARD_INVALID_FILTERS' USING ERRCODE = '22023';
  END IF;
  SELECT jsonb_build_object(
    'revision',r.revision,'rulesVersion',r.rules_version,'state',r.state,
    'periodStart',r.period_start,'period',r.period_kind,'award',r.award_kind,
    'publishedAt',r.published_at,
    'province',r.province,'municipality',r.municipality,
    'positions',coalesce(positions.rows, '[]'::jsonb)
  ) INTO payload
  FROM (
    SELECT s.* FROM swl_private.v59_award_revisions s
    WHERE s.period_start = p_start AND s.period_kind = 'YEAR' AND s.award_kind = p_award
      AND s.province IS NULL
      AND s.municipality IS NULL
      AND s.published_at <= now()
    ORDER BY (s.state = 'OFFICIAL') DESC,s.revision DESC
    LIMIT 1
  ) r
  LEFT JOIN LATERAL (
    SELECT jsonb_agg(jsonb_build_object(
      'place',a.place,'score',a.score,'playerId',a.player_id,
      'name',concat_ws(' ',p.first_name,p.last_name),'photoUrl',profile.photo_url,
      'stats',(
        SELECT coalesce(jsonb_object_agg(f.key,f.value), '{}'::jsonb)
        FROM jsonb_each(a.stats) f
        WHERE jsonb_typeof(f.value) = 'number' AND f.key IN (
          'games','hits','appearances','homeRuns','rbi','average',
          'outs','hitsAllowed','walks','strikeouts','earnedRuns','era','whip')
      )
    ) ORDER BY a.place,a.player_id) AS rows
    FROM swl_private.v59_award_positions a
    JOIN public.players p ON p.id = a.player_id
    LEFT JOIN LATERAL public.swl_v59_fan_players(p_player_id => a.player_id,p_limit => 1) profile ON true
    WHERE a.revision_id = r.id AND a.place <= 100
      AND swl_private.v59_fan_can_list(a.player_id)
  ) positions ON true;
  RETURN payload;
END
$standings$;

REVOKE ALL ON FUNCTION public.swl_v59_national_top_100(date,text)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_national_top_100(date,text) TO authenticated;

COMMIT;
