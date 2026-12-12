BEGIN;
SET LOCAL lock_timeout='5s';
DO $patch$
DECLARE target regprocedure; definition text; metadata jsonb;
BEGIN
  target := 'public.swl_pf_stadiums(uuid,text)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$   AND (s.approved OR (s.team_id=p_team AND public.swl_can_manage_roster(p_team)))
   AND NOT EXISTS (SELECT FROM swl_private.pf91_stadium_merge m WHERE m.source_id=s.id)$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$   AND (s.approved OR (s.team_id=p_team AND public.swl_can_manage_roster(p_team)))
   AND NOT EXISTS (SELECT FROM swl_private.pf91_stadium_merge m WHERE m.source_id=s.id)$old$,$new$   AND (s.approved OR (s.team_id=p_team AND public.swl_can_manage_roster(p_team)))$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_stadium_submit(uuid,text,text,text,text,text,numeric,numeric)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  PERFORM pg_advisory_xact_lock(591,91);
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
  INSERT INTO swl_private.pf_stadium(team_id,name,province,municipality,sector,address,latitude,longitude)$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  PERFORM pg_advisory_xact_lock(591,91);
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
  INSERT INTO swl_private.pf_stadium(team_id,name,province,municipality,sector,address,latitude,longitude)$old$,$new$  INSERT INTO swl_private.pf_stadium(team_id,name,province,municipality,sector,address,latitude,longitude)$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_stadium_submit_with_photo(uuid,text,text,text,text,text,numeric,numeric,text)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  INSERT INTO swl_private.pf_stadium_picture
    SELECT stadium,image FROM swl_private.pf_stadium WHERE id=stadium AND team_id=p_team AND NOT approved
    ON CONFLICT(stadium_id) DO NOTHING;$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  INSERT INTO swl_private.pf_stadium_picture
    SELECT stadium,image FROM swl_private.pf_stadium WHERE id=stadium AND team_id=p_team AND NOT approved
    ON CONFLICT(stadium_id) DO NOTHING;$old$,$new$  INSERT INTO swl_private.pf_stadium_picture VALUES(stadium,image);$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_send_challenge_at_stadium(uuid,uuid,text,timestamptz,uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$  WHERE s.id=coalesce((SELECT m.target_id FROM swl_private.pf91_stadium_merge m
    WHERE m.source_id=p_stadium_id),p_stadium_id)
    AND (s.approved OR s.team_id=p_home_team_id) FOR SHARE;$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$  WHERE s.id=coalesce((SELECT m.target_id FROM swl_private.pf91_stadium_merge m
    WHERE m.source_id=p_stadium_id),p_stadium_id)
    AND (s.approved OR s.team_id=p_home_team_id) FOR SHARE;$old$,$new$  WHERE s.id=p_stadium_id AND s.approved FOR SHARE;$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_game_stadium(uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$ LEFT JOIN swl_private.pf91_stadium_merge m ON m.source_id=l.stadium_id
 JOIN swl_private.pf_stadium s ON s.id=coalesce(m.target_id,l.stadium_id)
  AND (s.approved OR public.swl_can_manage_roster(c.home_team_id)
                  OR public.swl_can_manage_roster(c.away_team_id))$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$ LEFT JOIN swl_private.pf91_stadium_merge m ON m.source_id=l.stadium_id
 JOIN swl_private.pf_stadium s ON s.id=coalesce(m.target_id,l.stadium_id)
  AND (s.approved OR public.swl_can_manage_roster(c.home_team_id)
                  OR public.swl_can_manage_roster(c.away_team_id))$old$,$new$ JOIN swl_private.pf_stadium s ON s.id=l.stadium_id AND s.approved$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_game_stadium(uuid)'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$'latitude',s.latitude,'longitude',s.longitude,'photo_url',CASE WHEN s.approved THEN s.photo_url END$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$'latitude',s.latitude,'longitude',s.longitude,'photo_url',CASE WHEN s.approved THEN s.photo_url END$old$,$new$'latitude',s.latitude,'longitude',s.longitude,'photo_url',s.photo_url$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
  target := 'public.swl_pf_backoffice_stadiums()'::regprocedure;
  definition := pg_get_functiondef(target);
  IF cardinality(string_to_array(definition,$old$FROM public.swl_pf_stadium_review_queue() q
   WHERE NOT EXISTS(SELECT FROM swl_private.pf91_stadium_merge m WHERE m.source_id=q.id))$old$)) IS DISTINCT FROM 2
    THEN RAISE EXCEPTION 'PF91_CONTRATO_DIFERENTE %', target; END IF;
  SELECT to_jsonb(proc)-'prosrc' INTO STRICT metadata FROM pg_proc proc WHERE oid=target;
  EXECUTE replace(definition,$old$FROM public.swl_pf_stadium_review_queue() q
   WHERE NOT EXISTS(SELECT FROM swl_private.pf91_stadium_merge m WHERE m.source_id=q.id))$old$,$new$FROM public.swl_pf_stadium_review_queue() q)$new$);
  IF metadata IS DISTINCT FROM (SELECT to_jsonb(proc)-'prosrc' FROM pg_proc proc WHERE oid=target)
    THEN RAISE EXCEPTION 'PF91_PERMISOS_DIFERENTES %', target; END IF;
END
$patch$;
DROP FUNCTION public.swl_pf_backoffice_stadium_merge(uuid,uuid);
DROP FUNCTION swl_private.pf91_normalize(text);
-- Conserve aliases as audit history.
COMMIT;
