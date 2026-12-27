BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE TABLE swl_private.v59_award_revisions (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  period_start date NOT NULL CHECK (isfinite(period_start) AND extract(day FROM period_start) = 1),
  period_kind text NOT NULL CHECK (period_kind IN ('MONTH', 'YEAR')),
  award_kind text NOT NULL CHECK (award_kind IN ('BATTING', 'PITCHING')),
  province text,
  municipality text,
  revision integer NOT NULL CHECK (revision > 0),
  rules_version text NOT NULL CHECK (btrim(rules_version) <> ''),
  state text NOT NULL CHECK (state IN ('PROVISIONAL', 'OFFICIAL')),
  published_at timestamptz,
  CHECK (period_kind <> 'YEAR' OR extract(month FROM period_start) = 1),
  CHECK (municipality IS NULL OR province IS NOT NULL),
  CHECK (province IS NULL OR (province <> '' AND province = lower(btrim(province)))),
  CHECK (municipality IS NULL OR (municipality <> '' AND municipality = btrim(municipality))),
  CHECK (published_at IS NULL OR isfinite(published_at)),
  CHECK (state <> 'OFFICIAL' OR published_at IS NULL OR published_at >=
    ((period_start + CASE period_kind WHEN 'MONTH' THEN interval '1 month'
                      ELSE interval '1 year' END) AT TIME ZONE 'America/Santo_Domingo')),
  UNIQUE NULLS NOT DISTINCT (period_start, period_kind, award_kind, province, municipality, revision)
);

CREATE TABLE swl_private.v59_award_positions (
  revision_id bigint NOT NULL REFERENCES swl_private.v59_award_revisions(id) ON DELETE CASCADE,
  player_id uuid NOT NULL,
  place integer NOT NULL CHECK (place > 0),
  score numeric NOT NULL CHECK (score BETWEEN 0 AND 100),
  stats jsonb NOT NULL CHECK (jsonb_typeof(stats) = 'object'),
  PRIMARY KEY (revision_id, player_id)
);

ALTER TABLE swl_private.v59_award_revisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.v59_award_positions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_award_revisions, swl_private.v59_award_positions
  FROM PUBLIC, anon, authenticated, service_role;

-- Publicar requiere crear el encabezado en borrador, insertar sus puestos y
-- fijar published_at en una transacción. Toda corrección crea otra revisión.
CREATE FUNCTION swl_private.v59_award_freeze_revision() RETURNS trigger
LANGUAGE plpgsql SET search_path = ''
AS $freeze$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.published_at IS NOT NULL THEN
      RAISE EXCEPTION 'SWL_AWARD_INSERT_AS_DRAFT' USING ERRCODE = '55000';
    END IF;
    RETURN NEW;
  END IF;
  IF OLD.published_at IS NOT NULL THEN
    RAISE EXCEPTION 'SWL_AWARD_REVISION_FROZEN' USING ERRCODE = '55000';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END
$freeze$;

CREATE TRIGGER v59_award_freeze_revision
BEFORE INSERT OR UPDATE OR DELETE ON swl_private.v59_award_revisions
FOR EACH ROW EXECUTE FUNCTION swl_private.v59_award_freeze_revision();

CREATE FUNCTION swl_private.v59_award_freeze_positions() RETURNS trigger
LANGUAGE plpgsql SET search_path = ''
AS $freeze$
DECLARE
  target bigint;
  published timestamptz;
BEGIN
  IF TG_OP = 'UPDATE' AND OLD.revision_id <> NEW.revision_id THEN
    RAISE EXCEPTION 'SWL_AWARD_POSITION_REVISION_CHANGED' USING ERRCODE = '55000';
  END IF;
  target := CASE WHEN TG_OP = 'DELETE' THEN OLD.revision_id ELSE NEW.revision_id END;
  SELECT r.published_at INTO published FROM swl_private.v59_award_revisions r
    WHERE r.id = target FOR UPDATE;
  IF published IS NOT NULL THEN
    RAISE EXCEPTION 'SWL_AWARD_REVISION_FROZEN' USING ERRCODE = '55000';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END
$freeze$;

CREATE TRIGGER v59_award_freeze_positions
BEFORE INSERT OR UPDATE OR DELETE ON swl_private.v59_award_positions
FOR EACH ROW EXECUTE FUNCTION swl_private.v59_award_freeze_positions();

REVOKE ALL ON FUNCTION swl_private.v59_award_freeze_revision(), swl_private.v59_award_freeze_positions()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.swl_v59_award_standings(
  p_start date, p_period text, p_award text,
  p_province text DEFAULT NULL, p_municipality text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $standings$
DECLARE
  province_key text;
  payload jsonb;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'SWL_AWARD_AUTH_REQUIRED' USING ERRCODE = '42501';
  END IF;
  IF p_start IS NULL OR NOT isfinite(p_start) OR extract(day FROM p_start) <> 1
     OR p_period IS NULL OR p_period NOT IN ('MONTH','YEAR')
     OR (p_period = 'YEAR' AND extract(month FROM p_start) <> 1)
     OR p_award IS NULL OR p_award NOT IN ('BATTING','PITCHING') THEN
    RAISE EXCEPTION 'SWL_AWARD_INVALID_FILTERS' USING ERRCODE = '22023';
  END IF;
  province_key := lower(swl_private.v59_ranking_province_label(p_province));
  IF (p_province IS NOT NULL OR p_municipality IS NOT NULL) AND NOT EXISTS (
    SELECT FROM swl_private.v59_team_municipalities c
    WHERE lower(swl_private.v59_ranking_province_label(c.province)) = province_key
      AND (p_municipality IS NULL OR c.municipality = p_municipality)
  ) THEN
    RAISE EXCEPTION 'SWL_AWARD_INVALID_LOCATION' USING ERRCODE = '22023';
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
    WHERE s.period_start = p_start AND s.period_kind = p_period AND s.award_kind = p_award
      AND s.province IS NOT DISTINCT FROM province_key
      AND s.municipality IS NOT DISTINCT FROM p_municipality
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
          'games','hits','appearances','homeRuns','rbi','runs','onBase','slugging',
          'outs','hitsAllowed','walks','strikeouts','earnedRuns','era','whip')
      )
    ) ORDER BY a.place,a.player_id) AS rows
    FROM swl_private.v59_award_positions a
    JOIN public.players p ON p.id = a.player_id
    LEFT JOIN LATERAL public.swl_v59_fan_players(p_player_id => a.player_id,p_limit => 1) profile ON true
    WHERE a.revision_id = r.id AND a.place <= 5
      AND swl_private.v59_fan_can_list(a.player_id)
  ) positions ON true;
  RETURN payload;
END
$standings$;

REVOKE ALL ON FUNCTION public.swl_v59_award_standings(date,text,text,text,text)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_award_standings(date,text,text,text,text) TO authenticated;

COMMIT;
