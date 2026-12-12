BEGIN;
SET LOCAL lock_timeout = '5s';
DO $pf87$
DECLARE
  rpc regprocedure;
  definition text;
  expected text;
  replacement text;
  metadata jsonb;
BEGIN
  FOREACH rpc IN ARRAY ARRAY[
    'public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)'::regprocedure,
    'public.swl_v59_fan_game(uuid)'::regprocedure,
    'public.swl_v59_spectator_box_source(uuid)'::regprocedure
  ] LOOP
    definition := pg_get_functiondef(rpc);
    IF rpc = 'public.swl_v59_record_fielding_play(uuid,bigint,text,uuid,jsonb,jsonb)'::regprocedure THEN
      expected := $rule$INSERT INTO swl_private.v59_fielding_event(event_id, credits)
    VALUES (event.id, canonical);$rule$;
      replacement := $rule$IF p_data ? 'swl_fielding_route' AND putouts = actual_outs AND actual_outs > 0 THEN
    IF jsonb_typeof(p_data->'swl_fielding_route') IS DISTINCT FROM 'array'
    THEN RAISE EXCEPTION 'PF87_INVALID_ROUTE' USING ERRCODE='22023'; END IF;
    IF jsonb_array_length(p_data->'swl_fielding_route') NOT BETWEEN 1 AND 10
      OR EXISTS (
        SELECT FROM jsonb_array_elements_text(p_data->'swl_fielding_route') r(pos)
        WHERE NOT EXISTS (SELECT FROM jsonb_array_elements(canonical) c
                          WHERE c->>'position'=r.pos)
      )
      OR NOT EXISTS (
        SELECT FROM jsonb_array_elements(canonical) c
        WHERE c->>'position'=(p_data->'swl_fielding_route'->>-1)
          AND (c->>'putouts')::integer > 0
      )
    THEN RAISE EXCEPTION 'PF87_INVALID_ROUTE' USING ERRCODE='22023'; END IF;
    UPDATE public.swl_game_events
    SET event_data=jsonb_set(event_data,'{swl_fielding_route}',p_data->'swl_fielding_route')
    WHERE id=event.id;
  END IF;
  INSERT INTO swl_private.v59_fielding_event(event_id, credits)
    VALUES (event.id, canonical);$rule$;
      IF position('swl_fielding_reviewed' IN definition) = 0 THEN
        RAISE EXCEPTION 'PF87_REQUIRES_80';
      END IF;
    ELSE
      expected := $rule$'reverts_version', 'runner_id'$rule$;
      replacement := $rule$'reverts_version', 'swl_fielding_route', 'runner_id'$rule$;
    END IF;
    IF cardinality(string_to_array(definition, expected)) IS DISTINCT FROM 2 THEN
      RAISE EXCEPTION 'PF87_FUNCTION_MISMATCH %', rpc;
    END IF;
    SELECT to_jsonb(p) - 'prosrc' INTO STRICT metadata FROM pg_proc p WHERE oid=rpc;
    EXECUTE replace(definition, expected, replacement);
    IF metadata IS DISTINCT FROM (SELECT to_jsonb(p) - 'prosrc' FROM pg_proc p WHERE oid=rpc) THEN
      RAISE EXCEPTION 'PF87_FUNCTION_METADATA_CHANGED %', rpc;
    END IF;
  END LOOP;
END
$pf87$;
COMMIT;
