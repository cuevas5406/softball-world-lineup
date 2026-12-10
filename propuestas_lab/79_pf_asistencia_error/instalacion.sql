BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pf13$
DECLARE
  definition text := pg_get_functiondef(
    'public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)'::regprocedure);
  expected constant text := $rule$actual_outs = 0 AND EXISTS ($rule$;
BEGIN
  IF length(definition) - length(replace(definition, expected, '')) <> length(expected) THEN
    RAISE EXCEPTION 'PF-13: no coincide la validación de asistencias';
  END IF;
  EXECUTE replace(definition, expected, $rule$actual_outs = 0 AND NOT (p_action = 'ERROR' AND errors = 1) AND EXISTS ($rule$);
END;
$pf13$;

COMMIT;
