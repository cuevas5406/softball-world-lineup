BEGIN;
SET LOCAL lock_timeout='5s';
CREATE TABLE swl_private.pf_stadium_reviewer (
  account_id uuid PRIMARY KEY REFERENCES auth.users(id)
);
CREATE TABLE swl_private.pf_stadium_picture (
  stadium_id uuid PRIMARY KEY REFERENCES swl_private.pf_stadium(id),
  png bytea NOT NULL CHECK(octet_length(png) BETWEEN 33 AND 245760)
);
ALTER TABLE swl_private.pf_stadium_reviewer ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.pf_stadium_picture ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_stadium_reviewer,swl_private.pf_stadium_picture
  FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_stadium_submit_with_photo(
  p_team uuid,p_name text,p_province text,p_municipality text,p_sector text,p_address text,
  p_latitude numeric,p_longitude numeric,p_photo text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $submit$
DECLARE
  stadium uuid;
  image bytea;
  width integer;
  height integer;
BEGIN
  IF auth.uid() IS NULL OR public.swl_can_manage_roster(p_team) IS NOT TRUE
  THEN RAISE EXCEPTION 'PF_STADIUM_ACCESS' USING ERRCODE='42501'; END IF;
  IF p_photo IS NULL OR char_length(p_photo)>327680
  THEN RAISE EXCEPTION 'PF_STADIUM_PHOTO_SIZE' USING ERRCODE='22023'; END IF;
  image := decode(p_photo,'base64');
  IF octet_length(image) NOT BETWEEN 33 AND 245760
    OR substring(image,1,16)<>decode('89504e470d0a1a0a0000000d49484452','hex')
  THEN RAISE EXCEPTION 'PF_STADIUM_PHOTO_FORMAT' USING ERRCODE='22023'; END IF;
  IF get_byte(image,16)<>0 OR get_byte(image,17)<>0
    OR get_byte(image,20)<>0 OR get_byte(image,21)<>0
  THEN RAISE EXCEPTION 'PF_STADIUM_PHOTO_DIMENSIONS' USING ERRCODE='22023'; END IF;
  width := 256 * get_byte(image,18) + get_byte(image,19);
  height := 256 * get_byte(image,22) + get_byte(image,23);
  IF width NOT BETWEEN 1 AND 640 OR height NOT BETWEEN 1 AND 640
  THEN RAISE EXCEPTION 'PF_STADIUM_PHOTO_DIMENSIONS' USING ERRCODE='22023'; END IF;

  stadium := public.swl_pf_stadium_submit(p_team,p_name,p_province,p_municipality,
    p_sector,p_address,p_latitude,p_longitude);
  INSERT INTO swl_private.pf_stadium_picture VALUES(stadium,image);
  RETURN stadium;
END
$submit$;

CREATE FUNCTION public.swl_pf_stadium_review_queue()
RETURNS TABLE(id uuid,name text,municipality text,address text,approved boolean,has_photo boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $queue$
BEGIN
  IF NOT EXISTS (SELECT FROM swl_private.pf_stadium_reviewer WHERE account_id=auth.uid())
  THEN RAISE EXCEPTION 'PF_STADIUM_REVIEW_ACCESS' USING ERRCODE='42501'; END IF;
  RETURN QUERY SELECT s.id,s.name,s.municipality,s.address,s.approved,p.stadium_id IS NOT NULL
    FROM swl_private.pf_stadium s LEFT JOIN swl_private.pf_stadium_picture p ON p.stadium_id=s.id
    ORDER BY s.approved,s.name,s.id LIMIT 100;
END
$queue$;

CREATE FUNCTION public.swl_pf_stadium_picture(p_stadium uuid DEFAULT NULL,p_game uuid DEFAULT NULL)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $picture$
 SELECT encode(p.png,'base64') FROM swl_private.pf_stadium_picture p
 JOIN swl_private.pf_stadium s ON s.id=p.stadium_id
 WHERE auth.uid() IS NOT NULL AND (
   (p_game IS NULL AND p_stadium=s.id AND (s.approved OR EXISTS(
       SELECT FROM swl_private.pf_stadium_reviewer WHERE account_id=auth.uid())))
   OR (p_stadium IS NULL AND p_game IS NOT NULL AND s.approved AND EXISTS(
       SELECT FROM swl_private.pf_challenge_stadium c
       JOIN public.swl_v56_challenges h ON h.id=c.challenge_id
       WHERE c.stadium_id=s.id AND h.game_id=p_game
         AND public.swl_pf_game_stadium(p_game) IS NOT NULL)))
 LIMIT 1
$picture$;

CREATE FUNCTION public.swl_pf_stadium_review_decision(p_stadium uuid,p_approved boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $decision$
BEGIN
  IF NOT EXISTS (SELECT FROM swl_private.pf_stadium_reviewer WHERE account_id=auth.uid())
  THEN RAISE EXCEPTION 'PF_STADIUM_REVIEW_ACCESS' USING ERRCODE='42501'; END IF;
  IF p_approved IS NULL THEN RAISE EXCEPTION 'PF_STADIUM_REVIEW_INVALID' USING ERRCODE='22023'; END IF;
  PERFORM public.swl_pf_review_stadium(p_stadium,p_approved,'account:'||auth.uid()::text,
    (SELECT s.photo_url FROM swl_private.pf_stadium s WHERE s.id=p_stadium));
END
$decision$;
REVOKE ALL ON FUNCTION public.swl_pf_stadium_submit_with_photo(uuid,text,text,text,text,text,numeric,numeric,text),
  public.swl_pf_stadium_review_queue(),public.swl_pf_stadium_picture(uuid,uuid),
  public.swl_pf_stadium_review_decision(uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_stadium_submit_with_photo(uuid,text,text,text,text,text,numeric,numeric,text),
  public.swl_pf_stadium_review_queue(),public.swl_pf_stadium_picture(uuid,uuid),
  public.swl_pf_stadium_review_decision(uuid,boolean) TO authenticated;
COMMIT;
