-- CANDIDATA: reversión separada, requiere autorización. Conserva jugadas y respaldos.
BEGIN;
SET LOCAL lock_timeout='5s';
DO $patch$
DECLARE target regprocedure := 'public.swl_v56_apply_hit(uuid,bigint,uuid,integer,integer,integer,integer)'::regprocedure;
 definition text; metadata jsonb;
BEGIN
  definition:=pg_get_functiondef(target);
  SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE oid=target;
  IF cardinality(string_to_array(definition,$anchor$
  perform swl_private.pf102_capture_hit(g);$anchor$)) IS DISTINCT FROM 2
     OR cardinality(string_to_array(definition,$anchor$  perform swl_private.pf102_mark_hit(g);
$anchor$)) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'PF102_REVERSION_CONTRATO_DIFERENTE';
  END IF;
  definition:=replace(definition,$anchor$
  perform swl_private.pf102_capture_hit(g);$anchor$,'');
  definition:=replace(definition,$anchor$  perform swl_private.pf102_mark_hit(g);
$anchor$,'');
  EXECUTE definition;
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid=target)
  THEN RAISE EXCEPTION 'PF102_REVERSION_METADATOS_DIFERENTES'; END IF;
END
$patch$;
-- Retirar solo la capacidad anunciada por esta propuesta; conservar los eventos originales y las anulaciones.
UPDATE public.swl_game_events e SET event_data=e.event_data-'hit_undo_available'
FROM swl_private.pf102_hit_before saved
WHERE e.game_id=saved.game_id AND e.version=saved.version
  AND e.event_type='HIT' AND e.event_data->'hit_undo_available'='true'::jsonb;
DROP FUNCTION public.swl_v59_undo_last_hit(uuid,bigint);
DROP FUNCTION swl_private.pf102_mark_hit(public.swl_live_games);
DROP FUNCTION swl_private.pf102_capture_hit(public.swl_live_games);
-- La tabla privada queda intacta para auditoría; reinstalación requiere revisión explícita.
COMMIT;
