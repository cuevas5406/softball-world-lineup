BEGIN;
SET LOCAL lock_timeout='5s';
CREATE TABLE IF NOT EXISTS swl_private.pf91_stadium_merge (
  source_id uuid PRIMARY KEY REFERENCES swl_private.pf_stadium(id),
  target_id uuid NOT NULL REFERENCES swl_private.pf_stadium(id),
  actor_id uuid NOT NULL,
  merged_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK(source_id<>target_id)
);
ALTER TABLE swl_private.pf91_stadium_merge ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf91_stadium_merge FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.pf91_normalize(value text)
RETURNS text LANGUAGE sql IMMUTABLE STRICT SET search_path='' AS $norm$
  SELECT regexp_replace(translate(lower(btrim(value)),
        'áéíóúüñ','aeiouun'),'[[:space:]]+',' ','g');
$norm$;

CREATE FUNCTION public.swl_pf_backoffice_stadium_merge(p_source uuid,p_target uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $merge$
BEGIN
  PERFORM swl_private.pf_backoffice_require('stadiums');
  PERFORM pg_advisory_xact_lock(591,91);
  IF p_source IS NULL OR p_target IS NULL OR p_source=p_target
    OR NOT EXISTS (SELECT FROM swl_private.pf_stadium WHERE id=p_source)
    OR NOT EXISTS (SELECT FROM swl_private.pf_stadium WHERE id=p_target AND approved)
    OR EXISTS (SELECT FROM swl_private.pf91_stadium_merge
      WHERE source_id IN (p_source,p_target) OR target_id=p_source)
  THEN RAISE EXCEPTION 'PF_STADIUM_INVALID_MERGE' USING ERRCODE='22023'; END IF;
  INSERT INTO swl_private.pf91_stadium_merge(source_id,target_id,actor_id)
    VALUES(p_source,p_target,auth.uid());
END;
$merge$;
REVOKE ALL ON FUNCTION swl_private.pf91_normalize(text),
  public.swl_pf_backoffice_stadium_merge(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_backoffice_stadium_merge(uuid,uuid) TO authenticated;
DO $patch$
DECLARE target regprocedure; definition text; metadata jsonb;
BEGIN
  target := 'public.swl_pf_stadiums(uuid,text)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$   AND (s.approved OR (s.team_id=p_team AND public.swl_can_manage_roster(p_team)))$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$   AND (s.approved OR (s.team_id=p_team AND public.swl_can_manage_roster(p_team)))$old$,$new$   AND (s.approved OR (s.team_id=p_team AND public.swl_can_manage_roster(p_team)))
   AND NOT EXISTS (SELECT FROM swl_private.pf91_stadium_merge m WHERE m.source_id=s.id)$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_stadium_submit(uuid,text,text,text,text,text,numeric,numeric)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  INSERT INTO swl_private.pf_stadium(team_id,name,province,municipality,sector,address,latitude,longitude)$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  INSERT INTO swl_private.pf_stadium(team_id,name,province,municipality,sector,address,latitude,longitude)$old$,$new$  PERFORM pg_advisory_xact_lock(591,91);
  SELECT coalesce(m.target_id,s.id) INTO stadium_id
  FROM swl_private.pf_stadium s
  LEFT JOIN swl_private.pf91_stadium_merge m ON m.source_id=s.id
  WHERE (s.latitude=round(p_latitude,5) AND s.longitude=round(p_longitude,5))
     OR (swl_private.pf91_normalize(s.name)=swl_private.pf91_normalize(p_name)
         AND swl_private.pf91_normalize(s.province)=swl_private.pf91_normalize(p_province)
         AND swl_private.pf91_normalize(s.municipality)=swl_private.pf91_normalize(p_municipality))
     OR (swl_private.pf91_normalize(s.name)=swl_private.pf91_normalize(p_name)
         AND (power(s.latitude-p_latitude,2) + power((s.longitude-p_longitude) *
           cos(radians(p_latitude::double precision)),2)) <= power(50.0/111195,2))
  ORDER BY (s.team_id=p_team) DESC,s.approved DESC,s.id LIMIT 1;
  IF stadium_id IS NOT NULL THEN
    IF EXISTS (SELECT FROM swl_private.pf_stadium
      WHERE id=stadium_id AND (approved OR team_id=p_team)) THEN RETURN stadium_id; END IF;
    RAISE EXCEPTION 'PF_STADIUM_ALREADY_PENDING' USING ERRCODE='22023';
  END IF;
  INSERT INTO swl_private.pf_stadium(team_id,name,province,municipality,sector,address,latitude,longitude)$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_stadium_submit_with_photo(uuid,text,text,text,text,text,numeric,numeric,text)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  INSERT INTO swl_private.pf_stadium_picture VALUES(stadium,image);$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  INSERT INTO swl_private.pf_stadium_picture VALUES(stadium,image);$old$,$new$  INSERT INTO swl_private.pf_stadium_picture
    SELECT stadium,image FROM swl_private.pf_stadium WHERE id=stadium AND team_id=p_team AND NOT approved
    ON CONFLICT(stadium_id) DO NOTHING;$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_send_challenge_at_stadium(uuid,uuid,text,timestamptz,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  WHERE s.id=p_stadium_id AND s.approved FOR SHARE;$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  WHERE s.id=p_stadium_id AND s.approved FOR SHARE;$old$,$new$  WHERE s.id=coalesce((SELECT m.target_id FROM swl_private.pf91_stadium_merge m
    WHERE m.source_id=p_stadium_id),p_stadium_id)
    AND (s.approved OR s.team_id=p_home_team_id) FOR SHARE;$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_game_stadium(uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$ JOIN swl_private.pf_stadium s ON s.id=l.stadium_id AND s.approved$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$ JOIN swl_private.pf_stadium s ON s.id=l.stadium_id AND s.approved$old$,$new$ LEFT JOIN swl_private.pf91_stadium_merge m ON m.source_id=l.stadium_id
 JOIN swl_private.pf_stadium s ON s.id=coalesce(m.target_id,l.stadium_id)
  AND (s.approved OR public.swl_can_manage_roster(c.home_team_id)
                  OR public.swl_can_manage_roster(c.away_team_id))$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_game_stadium(uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$'latitude',s.latitude,'longitude',s.longitude,'photo_url',s.photo_url$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$'latitude',s.latitude,'longitude',s.longitude,'photo_url',s.photo_url$old$,$new$'latitude',s.latitude,'longitude',s.longitude,'photo_url',CASE WHEN s.approved THEN s.photo_url END$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_backoffice_stadiums()'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$FROM public.swl_pf_stadium_review_queue() q)$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$FROM public.swl_pf_stadium_review_queue() q)$old$,$new$FROM public.swl_pf_stadium_review_queue() q
   WHERE NOT EXISTS(SELECT FROM swl_private.pf91_stadium_merge m WHERE m.source_id=q.id))$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
END
$patch$;
COMMIT;
