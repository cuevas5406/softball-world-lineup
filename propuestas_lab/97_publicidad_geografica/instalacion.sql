BEGIN;
SET LOCAL lock_timeout='5s';

CREATE FUNCTION swl_private.pf97_zones_valid(input jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE z jsonb; level text; fields text[]; field text;
BEGIN
  IF jsonb_typeof(input) IS DISTINCT FROM 'array' THEN RETURN false; END IF;
  IF jsonb_array_length(input)>20 THEN RETURN false; END IF;
  FOR z IN SELECT value FROM jsonb_array_elements(input) LOOP
    IF jsonb_typeof(z) <> 'object' THEN RETURN false; END IF;
    level:=z->>'level';
    CASE level
      WHEN 'province' THEN fields:=ARRAY['province'];
      WHEN 'municipality' THEN fields:=ARRAY['province','municipality'];
      WHEN 'sector' THEN fields:=ARRAY['province','municipality','sector'];
      WHEN 'radius' THEN
        IF jsonb_typeof(z->'latitude') IS DISTINCT FROM 'number'
          OR jsonb_typeof(z->'longitude') IS DISTINCT FROM 'number'
          OR jsonb_typeof(z->'km') IS DISTINCT FROM 'number' THEN RETURN false; END IF;
        IF (z->>'latitude')::numeric NOT BETWEEN -90 AND 90
          OR (z->>'longitude')::numeric NOT BETWEEN -180 AND 180
          OR (z->>'km')::numeric<=0 OR (z->>'km')::numeric>500 THEN RETURN false; END IF;
        CONTINUE;
      ELSE RETURN false;
    END CASE;
    FOREACH field IN ARRAY fields LOOP
      IF jsonb_typeof(z->field) IS DISTINCT FROM 'string'
        OR length(btrim(z->>field)) NOT BETWEEN 1 AND 100 THEN RETURN false; END IF;
    END LOOP;
  END LOOP;
  RETURN true;
END $$;
REVOKE ALL ON FUNCTION swl_private.pf97_zones_valid(jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_ad_placement(p_placement text,p_teams uuid[] DEFAULT '{}')
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
  SELECT CASE p_placement
    WHEN 'capabilities' THEN '{"zones":true}'::jsonb
    WHEN 'banner' THEN (SELECT coalesce(jsonb_agg(to_jsonb(q)-'team_rank'-'id'
         ORDER BY q.team_rank DESC,q.starts DESC,q.id),'[]'::jsonb)
      FROM (SELECT c.id,c.name,c.image_url AS image,c.contact_url AS destination,c.website,c.whatsapp,c.phone,
          c.starts_at AS starts,c.ends_at AS ends,c.enabled,
          c.team_id IS NOT NULL AS team_rank,
          CASE WHEN c.team_id IS NULL THEN 'general' ELSE 'team' END AS scope,c.team_id AS target,
          coalesce(e.live->'zones','[]'::jsonb) AS zones
        FROM swl_private.v59_sponsor_campaign c
        LEFT JOIN swl_private.pf93_editorial e ON e.campaign_id=c.id AND e.kind='campaign'
        WHERE auth.uid() IS NOT NULL AND c.enabled
          AND swl_private.pf97_zones_valid(coalesce(e.live->'zones','[]')) AND c.starts_at<=now() AND c.ends_at>now()
          AND (c.team_id IS NULL OR (cardinality(p_teams)<=2 AND c.team_id=ANY(p_teams)))) q)
    WHEN 'carousel' THEN (SELECT coalesce(jsonb_agg(jsonb_build_object(
         'name',live->>'name','image',live->>'image_url','destination',live->>'destination',
         'starts',live->>'starts_at','ends',live->>'ends_at','enabled',true,'zones',coalesce(live->'zones','[]'))
         ORDER BY (live->>'position')::integer,id),'[]'::jsonb)
       FROM swl_private.pf93_editorial WHERE kind='carousel' AND live->'enabled'='true'::jsonb
         AND swl_private.pf97_zones_valid(coalesce(live->'zones','[]'))
         AND (live->>'starts_at')::timestamptz<=now() AND (live->>'ends_at')::timestamptz>now())
    ELSE '[]'::jsonb END
$$;
REVOKE ALL ON FUNCTION public.swl_pf_ad_placement(text,uuid[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_ad_placement(text,uuid[]) TO anon,authenticated;
DO $patch$
DECLARE fn regprocedure; old_body text; new_body text; definition text; metadata jsonb;
BEGIN
  FOR fn,old_body,new_body IN VALUES
    ('public.swl_pf_editorial(text,text,uuid,integer,jsonb)'::regprocedure,$old$   payload:=item.draft;
   IF p_kind='campaign' THEN$old$,$new$   payload:=item.draft;
   IF NOT swl_private.pf97_zones_valid(coalesce(payload->'zones','[]')) THEN
     RAISE EXCEPTION 'PF97_INVALID_ZONES' USING ERRCODE='22023';
   END IF;
   IF p_kind='campaign' THEN$new$),
    ('public.swl_pf_editorial(text,text,uuid,integer,jsonb)'::regprocedure,$old$   THEN RAISE EXCEPTION 'PF93_INVALID_DRAFT'; END IF;
   IF p_id IS NULL THEN$old$,$new$   THEN RAISE EXCEPTION 'PF93_INVALID_DRAFT'; END IF;
   IF NOT swl_private.pf97_zones_valid(coalesce(payload->'zones','[]')) THEN
     RAISE EXCEPTION 'PF97_INVALID_ZONES' USING ERRCODE='22023';
   END IF;
   IF p_id IS NULL THEN$new$),
    ('public.swl_v59_sponsor_campaigns(uuid[])'::regprocedure,$old$  FROM swl_private.v59_sponsor_campaign c
  WHERE auth.uid() IS NOT NULL AND c.enabled$old$,$new$  FROM swl_private.v59_sponsor_campaign c
  WHERE auth.uid() IS NOT NULL AND c.enabled
    AND NOT EXISTS (SELECT FROM swl_private.pf93_editorial e WHERE e.kind='campaign'
      AND e.campaign_id=c.id AND coalesce(e.live->'zones','[]')<>'[]'::jsonb)$new$),
    ('public.swl_pf_carousel()'::regprocedure,$old$ WHERE kind='carousel' AND live->'enabled'='true'::jsonb$old$,$new$ WHERE kind='carousel' AND live->'enabled'='true'::jsonb
   AND coalesce(live->'zones','[]')='[]'::jsonb$new$),
    ('public.swl_pf_backoffice_my_audit()'::regprocedure,$old$      ORDER BY a.recorded_at DESC,a.id DESC NULLS LAST,a.target_id), '[]'::jsonb)$old$,$new$        || jsonb_strip_nulls(jsonb_build_object(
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
      ORDER BY a.recorded_at DESC,a.id DESC NULLS LAST,a.target_id), '[]'::jsonb)$new$)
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
COMMIT;
