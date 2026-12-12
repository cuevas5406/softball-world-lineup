BEGIN;
SET LOCAL lock_timeout='5s';
DO $pf11$
DECLARE
  target regprocedure := 'public.swl_v59_fan_game(uuid)'::regprocedure;
  original text;
  definition text;
  metadata jsonb;
BEGIN
  SELECT prosrc,pg_get_functiondef(oid),to_jsonb(p)-'prosrc'
  INTO STRICT original,definition,metadata FROM pg_proc p WHERE oid=target;
  IF md5(original) <> '142c46c504b48682887dfbba53447ab9'
    OR length(original)-length(replace(original,$old$    UNION SELECT data->'event_data'->>'batter_id' FROM events
    UNION SELECT data->'event_data'->>'pitcher_id' FROM events
    UNION SELECT data->'event_data'->>'player_id' FROM events
$old$,'')) <> length($old$    UNION SELECT data->'event_data'->>'batter_id' FROM events
    UNION SELECT data->'event_data'->>'pitcher_id' FROM events
    UNION SELECT data->'event_data'->>'player_id' FROM events
$old$)
  THEN RAISE EXCEPTION 'PF84_CONTRATO_DIFERENTE'; END IF;
  EXECUTE replace(definition,$old$    UNION SELECT data->'event_data'->>'batter_id' FROM events
    UNION SELECT data->'event_data'->>'pitcher_id' FROM events
    UNION SELECT data->'event_data'->>'player_id' FROM events
$old$,$new$    UNION SELECT data->'event_data'->>'batter_id' FROM events
$new$);
  IF NOT EXISTS (SELECT FROM pg_proc p WHERE oid=target
    AND md5(prosrc)='1b8770bd24488def2bbedf540a9ee6fe' AND to_jsonb(p)-'prosrc'=metadata)
  THEN RAISE EXCEPTION 'PF84_DEFINICION_O_PERMISOS_DIFERENTES'; END IF;
END
$pf11$;
COMMIT;
