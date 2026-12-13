BEGIN;
SET LOCAL lock_timeout='5s';

CREATE FUNCTION public.swl_pf_backoffice_stadium_catalog()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  PERFORM swl_private.pf_backoffice_require('stadiums');
  RETURN (SELECT coalesce(jsonb_agg(to_jsonb(q) ORDER BY lower(q.name),q.id),'[]')
    FROM (
      SELECT s.id,s.name,s.province,s.municipality,s.sector,s.address,s.latitude,s.longitude,
        p.stadium_id IS NOT NULL AS has_photo,
        CASE WHEN p.stadium_id IS NULL THEN 'none' WHEN s.approved THEN 'published'
          WHEN EXISTS (SELECT FROM swl_private.pf_stadium_review r WHERE r.stadium_id=s.id)
          THEN 'private' ELSE 'pending' END AS photo_status,
        md5(to_jsonb(s)::text) AS revision
      FROM swl_private.pf_stadium s
      LEFT JOIN swl_private.pf_stadium_picture p ON p.stadium_id=s.id
      WHERE NOT EXISTS (SELECT FROM swl_private.pf91_stadium_merge m WHERE m.source_id=s.id)
    ) q);
END $$;

CREATE FUNCTION public.swl_pf_backoffice_stadium_edit(p_id uuid,p_revision text,p_data jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE current_row swl_private.pf_stadium;
  new_name text := regexp_replace(btrim(p_data->>'name'),'[[:space:]]+',' ','g');
  new_municipality text := regexp_replace(btrim(p_data->>'municipality'),'[[:space:]]+',' ','g');
  new_address text := btrim(coalesce(p_data->>'address',''));
  lat numeric := (p_data->>'latitude')::numeric;
  lng numeric := (p_data->>'longitude')::numeric;
BEGIN
  PERFORM swl_private.pf_backoffice_require('stadiums');
  PERFORM pg_advisory_xact_lock(591,91);
  SELECT * INTO current_row FROM swl_private.pf_stadium WHERE id=p_id FOR UPDATE;
  IF NOT FOUND OR EXISTS (SELECT FROM swl_private.pf91_stadium_merge WHERE source_id=p_id)
     OR p_revision IS DISTINCT FROM md5(to_jsonb(current_row)::text)
  THEN RAISE EXCEPTION 'PF_STADIUM_STALE' USING ERRCODE='40001'; END IF;
  IF coalesce(length(new_name),0) NOT BETWEEN 2 AND 120
     OR coalesce(length(new_municipality),0) NOT BETWEEN 2 AND 80 OR length(new_address)>180
     OR lat IS NULL OR lat NOT BETWEEN -90 AND 90 OR lng IS NULL OR lng NOT BETWEEN -180 AND 180
  THEN RAISE EXCEPTION 'PF_STADIUM_INVALID' USING ERRCODE='22023'; END IF;
  IF EXISTS (SELECT FROM swl_private.pf_stadium s WHERE s.id<>p_id AND (
    (s.latitude=round(lat,5) AND s.longitude=round(lng,5)) OR
    (swl_private.pf91_normalize(s.name)=swl_private.pf91_normalize(new_name) AND (
      (swl_private.pf91_normalize(s.province)=swl_private.pf91_normalize(current_row.province)
       AND swl_private.pf91_normalize(s.municipality)=swl_private.pf91_normalize(new_municipality))
      OR power(s.latitude-lat,2)+power((s.longitude-lng)*cos(radians(lat::double precision)),2)
         <= power(50.0/111195,2)))))
  THEN RAISE EXCEPTION 'PF_STADIUM_DUPLICATE' USING ERRCODE='23505'; END IF;
  UPDATE swl_private.pf_stadium
  SET name=new_name,municipality=new_municipality,address=new_address,latitude=lat,longitude=lng
  WHERE id=p_id;
  INSERT INTO swl_private.pf_backoffice_audit(account_id,action,target_id)
    VALUES(auth.uid(),'stadium_edit',p_id);
END $$;

REVOKE ALL ON FUNCTION public.swl_pf_backoffice_stadium_catalog(),
  public.swl_pf_backoffice_stadium_edit(uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_backoffice_stadium_catalog(),
  public.swl_pf_backoffice_stadium_edit(uuid,text,jsonb) TO authenticated;

DO $patch$
DECLARE fn regprocedure; before_body text; after_body text; definition text;
BEGIN
  FOR fn,before_body,after_body IN VALUES
    ('public.swl_pf_game_stadium(uuid)'::regprocedure,
      $old$  AND (s.approved OR public.swl_can_manage_roster(c.home_team_id)
                  OR public.swl_can_manage_roster(c.away_team_id))$old$,
      $new$  /* PF95: photo moderation does not gate stadium metadata */$new$),
    ('public.swl_pf_backoffice_stadium_merge(uuid,uuid)'::regprocedure,
      $old$WHERE id=p_target AND approved)$old$, $new$WHERE id=p_target)$new$)
  LOOP
    definition:=pg_get_functiondef(fn);
    IF cardinality(string_to_array(definition,before_body)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF95_CONTRATO_DIFERENTE %',fn; END IF;
    EXECUTE replace(definition,before_body,after_body);
  END LOOP;
END $patch$;
COMMIT;
