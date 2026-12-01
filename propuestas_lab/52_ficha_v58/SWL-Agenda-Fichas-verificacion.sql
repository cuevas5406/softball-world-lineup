-- Ejecutar únicamente en entorno aislado, dentro de la transacción de ensayo
-- después de crear las tres funciones y antes del ROLLBACK.
DO $test$
DECLARE
  signature text;
BEGIN
  FOREACH signature IN ARRAY ARRAY[
    'public.swl_v58_confirmed_schedule()',
    'public.swl_v58_runner_card(uuid,bigint,integer)',
    'public.swl_v58_public_player_stats_page(uuid,timestamptz,uuid,timestamptz,timestamptz,uuid)'
  ] LOOP
    IF has_function_privilege('anon',signature,'EXECUTE')
      OR NOT has_function_privilege('authenticated',signature,'EXECUTE')
    THEN RAISE EXCEPTION 'ACL_INVALID: %',signature; END IF;
    IF NOT EXISTS (SELECT FROM pg_proc WHERE oid=to_regprocedure(signature)
      AND provolatile='s' AND prosecdef
      AND proconfig @> ARRAY['search_path=""'])
    THEN RAISE EXCEPTION 'FUNCTION_CONTRACT_INVALID: %',signature; END IF;
  END LOOP;
END;
$test$;
-- Simular una sesión sin identidad autenticada.
SELECT set_config('request.jwt.claims','{}',true);
SELECT set_config('request.jwt.claim.sub','',true);
DO $test$
BEGIN
  IF auth.uid() IS NOT NULL THEN RAISE EXCEPTION 'TEST_SESSION_NOT_ANONYMOUS'; END IF;
  IF EXISTS (SELECT FROM public.swl_v58_confirmed_schedule())
    THEN RAISE EXCEPTION 'SCHEDULE_AUTH_BYPASS'; END IF;
  IF public.swl_v58_runner_card(NULL,NULL,1) IS NOT NULL
    THEN RAISE EXCEPTION 'RUNNER_AUTH_BYPASS'; END IF;
  BEGIN
    PERFORM public.swl_v58_public_player_stats_page(NULL);
    RAISE EXCEPTION 'STATS_AUTH_BYPASS';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END;
$test$;
-- Las pruebas con usuarios y partidos sintéticos deben añadirse y ejecutarse
-- antes de preparar cualquier instalación definitiva.
