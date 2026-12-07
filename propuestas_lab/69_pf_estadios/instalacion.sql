BEGIN;
SET LOCAL lock_timeout='5s';
CREATE TABLE swl_private.pf_stadium (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  team_id uuid NOT NULL REFERENCES public.teams(id),
  name text NOT NULL,
  province text NOT NULL,
  municipality text NOT NULL,
  sector text NOT NULL DEFAULT '',
  address text NOT NULL DEFAULT '',
  latitude numeric(8,5) NOT NULL CHECK(latitude BETWEEN -90 AND 90),
  longitude numeric(8,5) NOT NULL CHECK(longitude BETWEEN -180 AND 180),
  approved boolean NOT NULL DEFAULT false
);
CREATE UNIQUE INDEX pf_stadium_place ON swl_private.pf_stadium
  (lower(name),lower(province),lower(municipality));
CREATE UNIQUE INDEX pf_stadium_coordinates ON swl_private.pf_stadium(latitude,longitude);
ALTER TABLE swl_private.pf_stadium ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_stadium FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_pf_stadiums(p_team uuid DEFAULT NULL,p_term text DEFAULT '')
RETURNS TABLE(id uuid,name text,province text,municipality text,sector text,address text,
              latitude numeric,longitude numeric,approved boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $stadiums$
 SELECT s.id,s.name,s.province,s.municipality,s.sector,s.address,s.latitude,s.longitude,s.approved
 FROM swl_private.pf_stadium s
 WHERE auth.uid() IS NOT NULL
   AND (s.approved OR (s.team_id=p_team AND public.swl_can_manage_roster(p_team)))
   AND strpos(lower(concat_ws(' ',s.name,s.province,s.municipality,s.sector)),
              lower(btrim(left(coalesce(p_term,''),100))))>0
 ORDER BY lower(s.name),s.id
 LIMIT 60
$stadiums$;

CREATE FUNCTION public.swl_pf_stadium_submit(
  p_team uuid,p_name text,p_province text,p_municipality text,p_sector text,p_address text,
  p_latitude numeric,p_longitude numeric
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $stadium$
DECLARE stadium_id uuid;
BEGIN
  IF auth.uid() IS NULL OR public.swl_can_manage_roster(p_team) IS NOT TRUE THEN
    RAISE EXCEPTION 'PF_STADIUM_ACCESS' USING ERRCODE='42501';
  END IF;
  IF coalesce(char_length(btrim(p_name)),0) NOT BETWEEN 2 AND 120
     OR coalesce(char_length(btrim(p_province)),0) NOT BETWEEN 2 AND 80
     OR coalesce(char_length(btrim(p_municipality)),0) NOT BETWEEN 2 AND 80
     OR length(coalesce(p_sector,''))>120 OR length(coalesce(p_address,''))>180
     OR p_latitude IS NULL OR p_latitude NOT BETWEEN -90 AND 90
     OR p_longitude IS NULL OR p_longitude NOT BETWEEN -180 AND 180 THEN
    RAISE EXCEPTION 'PF_STADIUM_INVALID' USING ERRCODE='22023';
  END IF;
  INSERT INTO swl_private.pf_stadium(team_id,name,province,municipality,sector,address,latitude,longitude)
    VALUES(p_team,regexp_replace(btrim(p_name),'[[:space:]]+',' ','g'),
      regexp_replace(btrim(p_province),'[[:space:]]+',' ','g'),
      regexp_replace(btrim(p_municipality),'[[:space:]]+',' ','g'),
      btrim(coalesce(p_sector,'')),btrim(coalesce(p_address,'')),p_latitude,p_longitude)
    RETURNING id INTO stadium_id;
  RETURN stadium_id;
END
$stadium$;
REVOKE ALL ON FUNCTION public.swl_pf_stadiums(uuid,text),
  public.swl_pf_stadium_submit(uuid,text,text,text,text,text,numeric,numeric)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_stadiums(uuid,text),
  public.swl_pf_stadium_submit(uuid,text,text,text,text,text,numeric,numeric)
  TO authenticated;
COMMIT;
