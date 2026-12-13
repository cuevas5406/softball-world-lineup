BEGIN;
SET LOCAL lock_timeout='5s';
LOCK TABLE swl_private.pf93_editorial IN SHARE ROW EXCLUSIVE MODE;
DO $$ BEGIN
  IF EXISTS (SELECT FROM swl_private.pf93_editorial
    WHERE coalesce(live->'zones','[]')<>'[]'::jsonb OR coalesce(draft->'zones','[]')<>'[]'::jsonb)
  THEN RAISE EXCEPTION 'PF97_REVERSION_COBERTURA_EXISTENTE'; END IF;
END $$;
DO $patch$
DECLARE fn regprocedure; old_body text; new_body text; definition text; metadata jsonb;
BEGIN
  FOR fn,old_body,new_body IN VALUES
    ('public.swl_pf_editorial(text,text,uuid,integer,jsonb)'::regprocedure,$old$   payload:=item.draft;
   IF NOT swl_private.pf97_zones_valid(coalesce(payload->'zones','[]')) THEN
     RAISE EXCEPTION 'PF97_INVALID_ZONES' USING ERRCODE='22023';
   END IF;
   IF p_kind='campaign' THEN$old$,$new$   payload:=item.draft;
   IF p_kind='campaign' THEN$new$),
    ('public.swl_pf_editorial(text,text,uuid,integer,jsonb)'::regprocedure,$old$   THEN RAISE EXCEPTION 'PF93_INVALID_DRAFT'; END IF;
   IF NOT swl_private.pf97_zones_valid(coalesce(payload->'zones','[]')) THEN
     RAISE EXCEPTION 'PF97_INVALID_ZONES' USING ERRCODE='22023';
   END IF;
   IF p_id IS NULL THEN$old$,$new$   THEN RAISE EXCEPTION 'PF93_INVALID_DRAFT'; END IF;
   IF p_id IS NULL THEN$new$),
    ('public.swl_v59_sponsor_campaigns(uuid[])'::regprocedure,$old$  FROM swl_private.v59_sponsor_campaign c
  WHERE auth.uid() IS NOT NULL AND c.enabled
    AND NOT EXISTS (SELECT FROM swl_private.pf93_editorial e WHERE e.kind='campaign'
      AND e.campaign_id=c.id AND coalesce(e.live->'zones','[]')<>'[]'::jsonb)$old$,$new$  FROM swl_private.v59_sponsor_campaign c
  WHERE auth.uid() IS NOT NULL AND c.enabled$new$),
    ('public.swl_pf_carousel()'::regprocedure,$old$ WHERE kind='carousel' AND live->'enabled'='true'::jsonb
   AND coalesce(live->'zones','[]')='[]'::jsonb$old$,$new$ WHERE kind='carousel' AND live->'enabled'='true'::jsonb$new$),
    ('public.swl_pf_backoffice_my_audit()'::regprocedure,$old$        || jsonb_strip_nulls(jsonb_build_object(
          'object_name', CASE
            WHEN a.action IN ('stadium_approve','stadium_private','stadium_edit','stadium_merge')
              THEN (SELECT s.name FROM swl_private.pf_stadium s WHERE s.id=a.target_id)
            WHEN a.action IN ('sponsor_create','sponsor_update')
              THEN (SELECT c.name FROM swl_private.v59_sponsor_campaign c WHERE c.id=a.target_id)
            WHEN a.action='editorial_publish'
              THEN (SELECT e.live->>'name' FROM swl_private.pf93_editorial e WHERE e.id=a.target_id)
          END,
          'destination_name', (SELECT s.name FROM swl_private.pf_stadium s WHERE s.id=a.destination_id)
        ))
      ORDER BY a.recorded_at DESC,a.id DESC NULLS LAST,a.target_id), '[]'::jsonb)$old$,$new$      ORDER BY a.recorded_at DESC,a.id DESC NULLS LAST,a.target_id), '[]'::jsonb)$new$)
  LOOP
    definition:=pg_get_functiondef(fn);
    SELECT to_jsonb(p)-'prosrc' INTO STRICT metadata FROM pg_proc p WHERE oid=fn;
    IF cardinality(string_to_array(definition,old_body)) IS DISTINCT FROM 2 THEN
      RAISE EXCEPTION 'PF97_CONTRATO_DIFERENTE %',fn;
    END IF;
    EXECUTE replace(definition,old_body,new_body);
    IF metadata IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid=fn)
    THEN RAISE EXCEPTION 'PF97_METADATOS_DIFERENTES %',fn; END IF;
  END LOOP;
END $patch$;
DROP FUNCTION public.swl_pf_ad_placement(text,uuid[]);
DROP FUNCTION swl_private.pf97_zones_valid(jsonb);
COMMIT;
