BEGIN;
SET LOCAL lock_timeout='5s';

-- Candidate read-only API. Reuses the existing authenticated spectator and
-- CL evidence projections; never returns documents, contacts or raw private rows.
CREATE FUNCTION public.swl_v59_live_pitching_page(
 p_start date,p_period text,p_province text DEFAULT NULL,p_municipality text DEFAULT NULL,
 p_before_date timestamptz DEFAULT NULL,p_before_id uuid DEFAULT NULL,p_snapshot text DEFAULT NULL,p_sector text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE start_at timestamptz; end_at timestamptz; province_key text;
  scope_ids uuid[]; snapshot_key text; payload jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SWL_AWARD_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 IF p_start IS NULL OR NOT isfinite(p_start) OR extract(day FROM p_start)<>1
    OR p_period IS NULL OR p_period NOT IN ('MONTH','YEAR')
    OR (p_period='YEAR' AND extract(month FROM p_start)<>1)
    OR p_start>(now() AT TIME ZONE 'America/Santo_Domingo')::date
    OR (p_before_date IS NULL)<>(p_before_id IS NULL)
    OR (p_before_id IS NULL)<>(p_snapshot IS NULL) THEN
    RAISE EXCEPTION 'SWL_RANKING_INVALID_FILTERS' USING ERRCODE='22023';
 END IF;
 province_key:=lower(swl_private.v59_ranking_province_label(p_province));
 IF (p_province IS NOT NULL OR p_municipality IS NOT NULL) AND NOT EXISTS(
    SELECT FROM swl_private.v59_team_municipalities c
    WHERE lower(swl_private.v59_ranking_province_label(c.province))=province_key
      AND (p_municipality IS NULL OR c.municipality=p_municipality)) THEN
    RAISE EXCEPTION 'SWL_RANKING_INVALID_LOCATION' USING ERRCODE='22023';
 END IF;
 IF p_sector IS NOT NULL AND (p_province IS NULL OR p_municipality IS NULL OR
   NOT EXISTS(SELECT FROM public.swl_v59_ranking_sectors(p_province,p_municipality) s WHERE s.sector_key=p_sector)) THEN
   RAISE EXCEPTION 'SWL_RANKING_INVALID_SECTOR' USING ERRCODE='22023'; END IF;
 start_at:=p_start::timestamp AT TIME ZONE 'America/Santo_Domingo';
 end_at:=(p_start+CASE p_period WHEN 'MONTH' THEN interval '1 month' ELSE interval '1 year' END)
   AT TIME ZONE 'America/Santo_Domingo';
 IF p_before_date IS NOT NULL AND (p_before_date<start_at OR p_before_date>=end_at) THEN
   RAISE EXCEPTION 'SWL_RANKING_INVALID_CURSOR' USING ERRCODE='22023';
 END IF;
 SELECT coalesce(array_agg(t.id ORDER BY t.id),ARRAY[]::uuid[]) INTO scope_ids
 FROM public.teams t
 WHERE (p_province IS NULL OR lower(swl_private.v59_ranking_province_label(t.province::text))=province_key)
   AND (p_municipality IS NULL OR t.municipality=p_municipality)
   AND (p_sector IS NULL OR EXISTS(SELECT FROM swl_private.v59_current_ranking_sectors s
        WHERE s.team_id=t.id AND s.sector_key=p_sector));

 -- Every page verifies the same complete set of official game versions
 -- and represented team scope; a newly official result forces a fresh query.
 SELECT md5(scope_ids::text||':'||coalesce(string_agg(g.id::text||':'||g.version::text,',' ORDER BY g.id),''))
 INTO snapshot_key FROM public.swl_live_games g
 WHERE g.status='OFFICIAL' AND g.created_at>=start_at AND g.created_at<end_at
   AND (g.home_team_id=ANY(scope_ids) OR g.away_team_id=ANY(scope_ids));
 IF p_snapshot IS NOT NULL AND p_snapshot IS DISTINCT FROM snapshot_key THEN
   RAISE EXCEPTION 'SWL_RANKING_SNAPSHOT_CHANGED' USING ERRCODE='40001';
 END IF;

 WITH page AS MATERIALIZED (
   SELECT g.id,g.version,g.created_at,g.home_team_id,g.away_team_id,g.swl_cl_capture_enabled AS capture
   FROM public.swl_live_games g
   WHERE g.status='OFFICIAL' AND g.created_at>=start_at AND g.created_at<end_at
     AND (g.home_team_id=ANY(scope_ids) OR g.away_team_id=ANY(scope_ids))
     AND (p_before_date IS NULL OR (g.created_at,g.id)<(p_before_date,p_before_id))
   ORDER BY g.created_at DESC,g.id DESC LIMIT 6
 ), selected AS MATERIALIZED (
   SELECT * FROM page ORDER BY created_at DESC,id DESC LIMIT 5
 ), sources AS MATERIALIZED (
   SELECT s.id,s.version,s.created_at,
      ARRAY(SELECT a.team_id FROM unnest(ARRAY[s.home_team_id,s.away_team_id]) AS a(team_id) WHERE a.team_id=ANY(scope_ids)) AS scope,
      public.swl_v59_spectator_box_source(s.id)-'players' ||
      jsonb_build_object('evidence',CASE WHEN s.capture THEN
         public.swl_v57_cl_box_evidence(s.id,s.version) ELSE '[]'::jsonb END) AS source
   FROM selected s
 ), pitcher_ids AS (
   SELECT p.pitcher_id AS id FROM selected s JOIN public.swl_v56_pitching_events p
     ON p.game_id=s.id AND p.version<=s.version
   UNION SELECT l.pitcher_id FROM selected s JOIN public.swl_game_lineups l ON l.game_id=s.id
   UNION SELECT x.id FROM selected s JOIN public.swl_v56_pitcher_changes c
     ON c.game_id=s.id AND c.version<=s.version
     CROSS JOIN LATERAL(VALUES(c.old_pitcher_id),(c.new_pitcher_id)) x(id)
 )
 SELECT CASE WHEN EXISTS(SELECT FROM sources x WHERE x.source IS NULL
   OR x.source->'game'->>'id' IS DISTINCT FROM x.id::text
   OR x.source->'game'->>'version' IS DISTINCT FROM x.version::text
   OR x.source->'game'->>'status' IS DISTINCT FROM 'OFFICIAL'
   OR jsonb_typeof(x.source->'events') IS DISTINCT FROM 'array'
   OR jsonb_typeof(x.source->'pitches') IS DISTINCT FROM 'array'
   OR jsonb_typeof(x.source->'changes') IS DISTINCT FROM 'array'
   OR jsonb_typeof(x.source->'lineups') IS DISTINCT FROM 'array'
   OR jsonb_typeof(x.source->'evidence') IS DISTINCT FROM 'array')
 THEN NULL ELSE jsonb_build_object(
   'snapshot',snapshot_key,
   'games',coalesce((SELECT jsonb_agg(jsonb_build_object('source',s.source,'scope',s.scope)
       ORDER BY s.created_at DESC,s.id DESC) FROM sources s),'[]'::jsonb),
   'players',coalesce((SELECT jsonb_agg(jsonb_build_object('id',p.id,
       'name',concat_ws(' ',p.first_name,p.last_name)) ORDER BY p.id)
       FROM pitcher_ids i JOIN public.players p ON p.id=i.id
       WHERE swl_private.v59_fan_can_list(p.id)),'[]'::jsonb),
   'next',CASE WHEN (SELECT count(*) FROM page)>5 THEN
      (SELECT jsonb_build_object('date',s.created_at,'id',s.id) FROM selected s
        ORDER BY s.created_at,s.id LIMIT 1) ELSE NULL END)
 END INTO payload;
 IF payload IS NULL THEN RAISE EXCEPTION 'SWL_RANKING_INCOMPLETE_SOURCE'; END IF;
 RETURN payload;
END $$;
REVOKE ALL ON FUNCTION public.swl_v59_live_pitching_page(date,text,text,text,timestamptz,uuid,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_live_pitching_page(date,text,text,text,timestamptz,uuid,text,text)
 TO authenticated;
COMMIT;
