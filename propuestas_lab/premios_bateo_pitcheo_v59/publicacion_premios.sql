BEGIN;
SET LOCAL lock_timeout = '5s';

ALTER TABLE swl_private.v59_award_revisions
  ADD COLUMN publication_id uuid UNIQUE,
  ADD COLUMN pending_count integer NOT NULL DEFAULT 0 CHECK (pending_count >= 0);

CREATE TABLE swl_private.v59_award_publication_rules (
  award_kind text NOT NULL CHECK (award_kind IN ('BATTING','PITCHING')),
  rules_version text NOT NULL CHECK (btrim(rules_version) <> ''),
  official_approved boolean NOT NULL DEFAULT false,
  PRIMARY KEY (award_kind,rules_version)
);
ALTER TABLE swl_private.v59_award_publication_rules ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_award_publication_rules FROM PUBLIC, anon, authenticated, service_role;

-- La entrada se reserva al proceso interno. Los operadores y las pantallas
-- de usuario consumen la consulta pública de solo lectura.
CREATE FUNCTION swl_private.v59_publish_award(
  p_publication_id uuid, p_start date, p_period text, p_award text,
  p_province text, p_municipality text, p_state text, p_rules_version text,
  p_pending_count integer, p_positions jsonb
) RETURNS integer
LANGUAGE plpgsql SECURITY INVOKER SET search_path = ''
AS $publish$
DECLARE
  province_key text;
  payload jsonb;
  stored jsonb;
  current_revision swl_private.v59_award_revisions%ROWTYPE;
  approved boolean;
  next_revision integer;
  snapshot_id bigint;
BEGIN
  IF p_publication_id IS NULL OR p_start IS NULL OR NOT isfinite(p_start)
     OR extract(day FROM p_start) <> 1 OR p_period IS NULL OR p_period NOT IN ('MONTH','YEAR')
     OR (p_period = 'YEAR' AND extract(month FROM p_start) <> 1)
     OR p_start > (now() AT TIME ZONE 'America/Santo_Domingo')::date
     OR p_award IS NULL OR p_award NOT IN ('BATTING','PITCHING')
     OR p_state IS NULL OR p_state NOT IN ('PROVISIONAL','OFFICIAL')
     OR p_pending_count IS NULL OR p_pending_count < 0
     OR jsonb_typeof(p_positions) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'SWL_AWARD_INVALID_PUBLICATION' USING ERRCODE = '22023';
  END IF;

  province_key := lower(swl_private.v59_ranking_province_label(p_province));
  IF (p_province IS NOT NULL OR p_municipality IS NOT NULL) AND NOT EXISTS (
    SELECT FROM swl_private.v59_team_municipalities c
    WHERE lower(swl_private.v59_ranking_province_label(c.province)) = province_key
      AND (p_municipality IS NULL OR c.municipality = p_municipality)
  ) THEN
    RAISE EXCEPTION 'SWL_AWARD_INVALID_LOCATION' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT FROM jsonb_to_recordset(p_positions)
      AS p("playerId" uuid, place integer, score numeric, stats jsonb)
    WHERE p."playerId" IS NULL OR p.place IS NULL OR p.place < 1
       OR p.score IS NULL OR p.score NOT BETWEEN 0 AND 100
       OR jsonb_typeof(p.stats) IS DISTINCT FROM 'object'
  ) THEN
    RAISE EXCEPTION 'SWL_AWARD_INVALID_POSITIONS' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (
    WITH positions AS (
      SELECT p."playerId",p.place,p.score,
             rank() OVER (ORDER BY p.place) AS expected_place,
             lag(p.score) OVER (ORDER BY p.place,p."playerId") AS previous_score,
             min(p.score) OVER (PARTITION BY p.place) AS tied_score,
             count(*) OVER (PARTITION BY p."playerId") AS player_rows
      FROM jsonb_to_recordset(p_positions)
        AS p("playerId" uuid, place integer, score numeric)
    )
    SELECT FROM positions p WHERE p.place <> p.expected_place OR p.player_rows > 1
      OR p.score > p.previous_score OR p.score <> p.tied_score
  ) THEN
    RAISE EXCEPTION 'SWL_AWARD_INVALID_STANDINGS_ORDER' USING ERRCODE = '22023';
  END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.place,p."playerId"),'[]'::jsonb)
  INTO payload FROM jsonb_to_recordset(p_positions)
    AS p("playerId" uuid, place integer, score numeric, stats jsonb);

  -- Serializa revisiones de la misma selección incluso antes de su primer cierre.
  PERFORM pg_advisory_xact_lock(hashtextextended(
    jsonb_build_array(p_start,p_period,p_award,province_key,p_municipality)::text, 0));

  SELECT * INTO current_revision FROM swl_private.v59_award_revisions r
  WHERE r.publication_id = p_publication_id;
  IF FOUND THEN
    SELECT coalesce(jsonb_agg(jsonb_build_object('playerId',p.player_id,'place',p.place,
      'score',p.score,'stats',p.stats) ORDER BY p.place,p.player_id),'[]'::jsonb)
    INTO stored FROM swl_private.v59_award_positions p WHERE p.revision_id=current_revision.id;
    IF (current_revision.period_start,current_revision.period_kind,current_revision.award_kind,
        current_revision.province,current_revision.municipality,current_revision.state,
        current_revision.rules_version,current_revision.pending_count,stored)
       IS DISTINCT FROM (p_start,p_period,p_award,province_key,p_municipality,p_state,
         p_rules_version,p_pending_count,payload) THEN
      RAISE EXCEPTION 'SWL_AWARD_PUBLICATION_ID_CONFLICT' USING ERRCODE = '22023';
    END IF;
    RETURN current_revision.revision;
  END IF;

  SELECT r.official_approved INTO approved FROM swl_private.v59_award_publication_rules r
  WHERE r.award_kind=p_award AND r.rules_version=p_rules_version;
  IF NOT FOUND OR (p_state='OFFICIAL' AND NOT approved) THEN
    RAISE EXCEPTION 'SWL_AWARD_RULES_NOT_APPROVED' USING ERRCODE = '55000';
  END IF;
  IF p_state='OFFICIAL' AND (p_pending_count <> 0 OR now() <
    ((p_start + CASE p_period WHEN 'MONTH' THEN interval '1 month'
                 ELSE interval '1 year' END) AT TIME ZONE 'America/Santo_Domingo')) THEN
    RAISE EXCEPTION 'SWL_AWARD_PERIOD_OR_COVERAGE_PENDING' USING ERRCODE = '55000';
  END IF;

  IF EXISTS (
    SELECT FROM jsonb_to_recordset(payload) AS p("playerId" uuid)
    WHERE NOT coalesce(swl_private.v59_fan_can_list(p."playerId"),false)
  ) THEN
    RAISE EXCEPTION 'SWL_AWARD_PLAYER_VISIBILITY_CHANGED' USING ERRCODE = '55000';
  END IF;

  SELECT coalesce(max(r.revision),0)+1 INTO next_revision
  FROM swl_private.v59_award_revisions r WHERE r.period_start=p_start AND r.period_kind=p_period
    AND r.award_kind=p_award AND r.province IS NOT DISTINCT FROM province_key
    AND r.municipality IS NOT DISTINCT FROM p_municipality;
  INSERT INTO swl_private.v59_award_revisions
    (period_start,period_kind,award_kind,province,municipality,revision,state,
     rules_version,publication_id,pending_count)
  VALUES (p_start,p_period,p_award,province_key,p_municipality,next_revision,p_state,
          p_rules_version,p_publication_id,p_pending_count)
  RETURNING id INTO snapshot_id;
  INSERT INTO swl_private.v59_award_positions (revision_id,player_id,place,score,stats)
  SELECT snapshot_id,p."playerId",p.place,p.score,p.stats
  FROM jsonb_to_recordset(payload) AS p("playerId" uuid,place integer,score numeric,stats jsonb);
  UPDATE swl_private.v59_award_revisions SET published_at=now() WHERE id=snapshot_id;
  RETURN next_revision;
END
$publish$;

CREATE FUNCTION swl_private.v59_publish_batting_award(
  p_publication_id uuid, p_start date, p_period text, p_province text, p_municipality text,
  p_state text, p_rules_version text
) RETURNS integer
LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $batting$
  WITH scores AS MATERIALIZED (
    SELECT s.* FROM swl_private.v59_award_batting_scores(p_start,p_period,p_province,p_municipality) s
  ), totals AS (
    SELECT c.player_id, sum(c.h) AS hits, sum(c.hr) AS home_runs, sum(c.rbi) AS rbi, sum(c.r) AS runs
    FROM swl_private.v59_award_batting_credits(p_start,p_period,p_province,p_municipality) c
    JOIN scores s ON s.player_id=c.player_id AND s.place IS NOT NULL
    GROUP BY c.player_id
  )
  SELECT swl_private.v59_publish_award(
    p_publication_id,p_start,p_period,'BATTING',p_province,p_municipality,p_state,p_rules_version,
    count(*) FILTER (WHERE s.place IS NULL)::integer,
    coalesce(jsonb_agg(jsonb_build_object('playerId',s.player_id,'place',s.place,'score',s.score,
      'stats',jsonb_build_object('games',s.games,'appearances',s.appearances,'hits',t.hits,
       'homeRuns',t.home_runs,'rbi',t.rbi,'runs',t.runs,'onBase',s.on_base,'slugging',s.slugging))
       ORDER BY s.place,s.player_id) FILTER (WHERE s.place IS NOT NULL),'[]'::jsonb)
  )
  FROM scores s LEFT JOIN totals t ON t.player_id=s.player_id;
$batting$;

REVOKE ALL ON FUNCTION swl_private.v59_publish_award(uuid,date,text,text,text,text,text,text,integer,jsonb),
  swl_private.v59_publish_batting_award(uuid,date,text,text,text,text,text)
FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
