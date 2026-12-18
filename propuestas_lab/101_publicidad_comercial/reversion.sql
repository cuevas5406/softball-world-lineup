BEGIN;
SET LOCAL lock_timeout = '5s';
DO $patch$
DECLARE definition text; original text; replacement text;
BEGIN
  definition:=pg_get_functiondef('public.swl_pf_ad_placement(text,uuid[])'::regprocedure);
  FOR replacement,original IN VALUES
    ($a$'{"zones":true}'::jsonb$a$,$b$'{"zones":true,"commercial":true}'::jsonb$b$),
    ($a$coalesce(e.live->'zones','[]'::jsonb) AS zones$a$,
     $b$coalesce(e.live->'zones','[]'::jsonb) AS zones,e.id AS editorial_id,e.live->'commercial' AS commercial$b$),
    ($a$'enabled',true,'zones',coalesce(live->'zones','[]'))$a$,
     $b$'enabled',true,'zones',coalesce(live->'zones','[]'),'editorial_id',id,'commercial',live->'commercial')$b$)
  LOOP
    IF cardinality(string_to_array(definition,original)) IS DISTINCT FROM 2 THEN
      RAISE EXCEPTION 'PF101_CONTRATO_PLACEMENT_DIFERENTE';
    END IF;
    definition:=replace(definition,original,replacement);
  END LOOP;
  EXECUTE definition;
END $patch$;
DROP FUNCTION public.swl_pf_ad_commercial_event(uuid,uuid,text,text);
DROP FUNCTION public.swl_pf_ad_commercial_report();
DROP TRIGGER pf101_editorial_terms ON swl_private.pf93_editorial;
DROP FUNCTION swl_private.pf101_editorial_terms();
DROP FUNCTION swl_private.pf101_valid_terms(jsonb);
-- Las tablas privadas y el trabajo de retención se conservan durante su plazo.
COMMIT;
