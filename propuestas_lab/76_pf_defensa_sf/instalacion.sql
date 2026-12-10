BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pf13$
DECLARE
  current_definition text := pg_get_functiondef(
    'public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)'::regprocedure);
  credit_limit constant text := $rule$NOT BETWEEN 1 AND 9$rule$;
  positions constant text := $rule$'SS','LF','CF','RF')$rule$;
BEGIN
  IF strpos(current_definition, credit_limit) = 0
     OR strpos(current_definition, positions) = 0
     OR length(current_definition) - length(replace(current_definition, credit_limit, '')) <> length(credit_limit)
     OR length(current_definition) - length(replace(current_definition, positions, '')) <> length(positions) THEN
    RAISE EXCEPTION 'PF-13: el contrato de créditos no coincide con el esperado';
  END IF;
  EXECUTE replace(
    replace(current_definition, credit_limit, $rule$NOT BETWEEN 1 AND 10$rule$),
    positions, $rule$'SS','LF','CF','RF','SF')$rule$);
END;
$pf13$;

COMMIT;
