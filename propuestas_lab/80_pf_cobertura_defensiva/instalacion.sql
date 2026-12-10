BEGIN;
SET LOCAL lock_timeout = '5s';
DO $pf15$
DECLARE
  definition text := pg_get_functiondef('public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)'::regprocedure);
  expected constant text := $rule$INSERT INTO swl_private.v59_fielding_event(event_id, credits)
    VALUES (event.id, canonical);$rule$;
BEGIN
  IF length(definition)-length(replace(definition,expected,'')) <> length(expected) THEN
    RAISE EXCEPTION 'PF15_COVERAGE_CONTRACT_MISMATCH';
  END IF;
  EXECUTE replace(definition,expected,$rule$IF p_data->'swl_fielding_reviewed' = 'true'::jsonb
      AND putouts = actual_outs AND (p_action <> 'ERROR' OR errors = 1) THEN
    SELECT jsonb_agg(value || '{"reviewed":true}'::jsonb ORDER BY ordinality)
    INTO canonical FROM jsonb_array_elements(canonical) WITH ORDINALITY;
  END IF;
  INSERT INTO swl_private.v59_fielding_event(event_id, credits)
    VALUES (event.id, canonical);$rule$);
END;
$pf15$;

DO $pf15$
DECLARE
  definition text := pg_get_functiondef('swl_private.v59_credit_catcher_on_strikeout()'::regprocedure);
  expected constant text := $rule$'errors', 0
$rule$;
BEGIN
  IF length(definition)-length(replace(definition,expected,'')) <> length(expected) THEN
    RAISE EXCEPTION 'PF15_COVERAGE_CONTRACT_MISMATCH';
  END IF;
  EXECUTE replace(definition,expected,$rule$'errors', 0, 'reviewed', true
$rule$);
END;
$pf15$;

DO $pf15$
DECLARE
  definition text := pg_get_functiondef('swl_private.v59_visible_fielding(bigint,uuid)'::regprocedure);
  expected constant text := $rule$jsonb_agg(c.value ORDER BY c.ordinality)$rule$;
BEGIN
  IF length(definition)-length(replace(definition,expected,'')) <> length(expected) THEN
    RAISE EXCEPTION 'PF15_COVERAGE_CONTRACT_MISMATCH';
  END IF;
  EXECUTE replace(definition,expected,$rule$jsonb_agg(c.value || CASE
      WHEN c.value->'reviewed' = 'true'::jsonb AND g.status='OFFICIAL'
       AND g.inning>=1 AND g.outs BETWEEN 0 AND 2 AND g.is_top IS NOT NULL THEN
        jsonb_build_object('reviewed_credit_count',jsonb_array_length(f.credits),
          'official_team_outs',3*(g.inning-1) + CASE
            WHEN e.is_top = g.is_top THEN g.outs WHEN e.is_top THEN 3 ELSE 0 END)
      ELSE '{}'::jsonb END ORDER BY c.ordinality)$rule$);
END;
$pf15$;

COMMIT;
