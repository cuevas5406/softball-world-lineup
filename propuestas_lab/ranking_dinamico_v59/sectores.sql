BEGIN;
SET LOCAL lock_timeout='5s';
-- Localidad del equipo declarada por su mánager. No domicilio de jugadores.
CREATE TABLE swl_private.v59_ranking_team_sectors (
 team_id uuid PRIMARY KEY REFERENCES public.teams(id) ON DELETE CASCADE,
 province_key text NOT NULL,
 municipality text NOT NULL,
 sector text NOT NULL CHECK (char_length(sector) BETWEEN 1 AND 80 AND sector !~ '[[:cntrl:]]')
);
ALTER TABLE swl_private.v59_ranking_team_sectors ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.v59_ranking_team_sectors FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.v59_ranking_sector_key(p_value text)
RETURNS text LANGUAGE sql IMMUTABLE STRICT SET search_path='' AS $$
 SELECT lower(btrim(regexp_replace(p_value,'[[:space:]]+',' ','g')))
$$;
REVOKE ALL ON FUNCTION swl_private.v59_ranking_sector_key(text) FROM PUBLIC,anon,authenticated,service_role;

CREATE VIEW swl_private.v59_current_ranking_sectors AS
 SELECT s.team_id,s.province_key,s.municipality,s.sector,
   swl_private.v59_ranking_sector_key(s.sector) AS sector_key
 FROM swl_private.v59_ranking_team_sectors s JOIN public.teams t ON t.id=s.team_id
 WHERE s.province_key=lower(swl_private.v59_ranking_province_label(t.province::text))
 AND s.municipality=t.municipality;
REVOKE ALL ON swl_private.v59_current_ranking_sectors FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.swl_v59_ranking_sectors(p_province text,p_municipality text)
RETURNS TABLE(sector_key text,sector text) LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SWL_RANKING_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT s.sector_key,min(s.sector)
 FROM swl_private.v59_current_ranking_sectors s
 WHERE s.province_key=lower(swl_private.v59_ranking_province_label(p_province))
 AND s.municipality=p_municipality GROUP BY s.sector_key ORDER BY min(s.sector);
END $$;
CREATE FUNCTION public.swl_v59_team_ranking_sector(p_team_id uuid)
RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR public.swl_can_manage_roster(p_team_id) IS NOT TRUE THEN
   RAISE EXCEPTION 'SWL_RANKING_MANAGER_REQUIRED' USING ERRCODE='42501'; END IF;
 RETURN (SELECT s.sector FROM swl_private.v59_current_ranking_sectors s WHERE s.team_id=p_team_id);
END $$;
CREATE FUNCTION public.swl_v59_set_team_ranking_sector(p_team_id uuid,p_expected text,p_sector text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_province text; v_town text; previous text; cleaned text;
BEGIN
 IF auth.uid() IS NULL OR public.swl_can_manage_roster(p_team_id) IS NOT TRUE THEN
   RAISE EXCEPTION 'SWL_RANKING_MANAGER_REQUIRED' USING ERRCODE='42501'; END IF;
 SELECT lower(swl_private.v59_ranking_province_label(t.province::text)),t.municipality
 INTO v_province,v_town FROM public.teams t WHERE t.id=p_team_id FOR UPDATE;
 IF NOT FOUND OR public.swl_can_manage_roster(p_team_id) IS NOT TRUE THEN
   RAISE EXCEPTION 'SWL_RANKING_MANAGER_REQUIRED' USING ERRCODE='42501'; END IF;
 SELECT s.sector INTO previous FROM swl_private.v59_current_ranking_sectors s WHERE s.team_id=p_team_id;
 IF previous IS DISTINCT FROM p_expected THEN
   RAISE EXCEPTION 'SWL_RANKING_SECTOR_CHANGED' USING ERRCODE='40001'; END IF;
 IF p_sector IS NULL OR btrim(p_sector)='' THEN
   DELETE FROM swl_private.v59_ranking_team_sectors WHERE team_id=p_team_id;
   RETURN NULL;
 END IF;
 cleaned:=btrim(regexp_replace(p_sector,'[[:space:]]+',' ','g'));
 IF char_length(cleaned) NOT BETWEEN 1 AND 80 OR p_sector ~ '[[:cntrl:]]'
 OR NOT EXISTS(SELECT FROM swl_private.v59_team_municipalities c
   WHERE lower(swl_private.v59_ranking_province_label(c.province))=v_province AND c.municipality=v_town) THEN
   RAISE EXCEPTION 'SWL_RANKING_SECTOR_INVALID' USING ERRCODE='22023'; END IF;
 INSERT INTO swl_private.v59_ranking_team_sectors(team_id,province_key,municipality,sector)
 VALUES (p_team_id,v_province,v_town,cleaned)
 ON CONFLICT(team_id) DO UPDATE SET province_key=excluded.province_key,
   municipality=excluded.municipality,sector=excluded.sector;
 RETURN cleaned;
END $$;
REVOKE ALL ON FUNCTION public.swl_v59_ranking_sectors(text,text),
 public.swl_v59_team_ranking_sector(uuid),public.swl_v59_set_team_ranking_sector(uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_ranking_sectors(text,text),
 public.swl_v59_team_ranking_sector(uuid),public.swl_v59_set_team_ranking_sector(uuid,text,text) TO authenticated;
COMMIT;
