BEGIN ISOLATION LEVEL REPEATABLE READ;
SET LOCAL lock_timeout='5s';
DO $preflight$
DECLARE item record; got text;
BEGIN
 FOR item IN SELECT * FROM (VALUES
 ('public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb)','86e9921f80b7b718cbe17a3daecf3605'),
 ('public.swl_v59_spectator_box_source(uuid)','5eb86fa00ee646dd50da87268369fb66'),
 ('public.swl_v57_cl_box_evidence(uuid,bigint)','aa036ea53e4cc5ec47158ab30f96bcc2'),
 ('public.swl_v59_fan_players(text,uuid,uuid,integer,integer)','1d46a0086007ea6de82597820add5ff0'),
 ('public.swl_can_manage_roster(uuid)','393e41b5296a23c32b922534d51c9162'),
 ('swl_private.v59_award_batting_credits(date,text,text,text)','4aa15eb0f480d83a9692dddc27266029'),
 ('swl_private.v59_notice_emit(text,text,text,text,uuid,uuid,uuid,uuid,boolean,uuid)','b481764d27c8d938e0bca5f192838360'),
 ('swl_private.v59_ranking_province_label(text)','e5abdd9808c64bacac8e4e90ef1a96ca'),
 ('swl_private.v59_fan_can_list(uuid)','73a4f2a0782efbbb91b25098de7132ba')
 ) AS expected(signature,hash)
 LOOP
  SELECT md5(prosrc) INTO got FROM pg_proc WHERE oid=to_regprocedure(item.signature);
  IF got IS DISTINCT FROM item.hash THEN RAISE EXCEPTION 'SWL_DEPENDENCY_CHANGED: %',item.signature; END IF;
 END LOOP;
 IF to_regclass('swl_private.v59_ranking_team_sectors') IS NOT NULL
 OR to_regprocedure('public.swl_v59_live_batting_top(date,text,text,text,integer,text)') IS NOT NULL
 OR to_regprocedure('public.swl_v59_live_pitching_page(date,text,text,text,timestamptz,uuid,text,text)') IS NOT NULL
 OR to_regprocedure('swl_private.v59_double_ready_emit(uuid)') IS NOT NULL
 THEN RAISE EXCEPTION 'SWL_ALREADY_INSTALLED_OR_PARTIAL'; END IF;
END $preflight$;

-- Compare exact rows within one consistent snapshot; never return their contents.
CREATE TEMP TABLE swl_final_before ON COMMIT DROP AS SELECT
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(g)::text),'' ORDER BY g.id),'')) FROM public.swl_live_games g) games,
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(e)::text),'' ORDER BY e.id),'')) FROM public.swl_game_events e) events,
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(p)::text),'' ORDER BY p.id),'')) FROM public.players p) players,
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(t)::text),'' ORDER BY t.id),'')) FROM public.teams t) teams,
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(c)::text),'' ORDER BY c.id),'')) FROM public.swl_v56_challenges c) challenges,
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(n)::text),'' ORDER BY n.id),'')) FROM swl_private.v59_notice_inbox n) notices;

-- ranking_dinamico_v59/sectores.sql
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

-- ranking_dinamico_v59/bateo.sql
SET LOCAL lock_timeout='5s';

CREATE FUNCTION swl_private.v59_live_batting_scores_by_sector(
  p_start date, p_period text, p_province text, p_municipality text, p_sector text
)
RETURNS TABLE (player_id uuid, place bigint, score numeric, stats jsonb)
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = ''
AS $scores$
 WITH credits AS MATERIALIZED (
   SELECT c.*, date_trunc('month', g.created_at AT TIME ZONE 'America/Santo_Domingo')::date AS month_start
   FROM swl_private.v59_award_batting_credits(p_start,p_period,p_province,p_municipality) c
   JOIN public.swl_live_games g ON g.id=c.game_id
   WHERE p_sector IS NULL OR EXISTS (
     SELECT FROM swl_private.v59_current_ranking_sectors s
     WHERE s.team_id=c.team_id AND s.sector_key=p_sector)
 ), totals AS (
   SELECT c.player_id,c.month_start,
          count(DISTINCT c.game_id) FILTER (WHERE c.ab+c.bb+c.sf>0) AS games,
          sum(c.ab+c.bb+c.sf) AS appearances,sum(c.ab) AS at_bats,
          sum(c.h) AS hits,sum(c.hr) AS home_runs,
          CASE WHEN count(c.rbi)=count(*) THEN sum(c.rbi) END AS rbi
   FROM credits c
   GROUP BY GROUPING SETS ((c.player_id,c.month_start),(c.player_id))
 ), eligible AS (
   SELECT t.*,t.hits::numeric/t.at_bats AS average
   FROM totals t
   WHERE t.at_bats>0 AND t.games>0 AND t.appearances*2>=5*t.games
 ), observations AS (
   SELECT e.player_id,e.month_start,m.weighted_value,
          rank() OVER category AS category_place,
          count(*) OVER (PARTITION BY e.month_start,m.category,m.weighted_value) AS peers,
          count(*) OVER (PARTITION BY e.month_start,m.category) AS population
   FROM eligible e
   CROSS JOIN LATERAL (VALUES ('H',e.hits::numeric),('HR',e.home_runs::numeric),
     ('CI',e.rbi::numeric),('AVE',e.average)) m(category,weighted_value)
   WHERE e.rbi IS NOT NULL
   WINDOW category AS (PARTITION BY e.month_start,m.category ORDER BY m.weighted_value DESC)
 ), balances AS (
   SELECT o.player_id,o.month_start,avg(
     CASE WHEN o.population=1 THEN 100::numeric
          ELSE 100::numeric*(2*(o.population-o.category_place)-(o.peers-1))
               /(2*(o.population-1)) END
   ) AS points
   FROM observations o
   GROUP BY o.player_id,o.month_start
 ), active_months AS (
   SELECT count(DISTINCT month_start) AS total FROM balances
 ), annual_points AS (
   SELECT b.player_id,sum(b.points)/nullif(m.total,0) AS points
   FROM balances b CROSS JOIN active_months m
   WHERE b.month_start IS NOT NULL
   GROUP BY b.player_id,m.total
 ), candidates AS (
   SELECT e.*,b.points AS accumulated_points,
          CASE WHEN p_period='MONTH' THEN b.points ELSE a.points END AS result_points
   FROM eligible e
   LEFT JOIN balances b ON b.player_id=e.player_id AND b.month_start IS NULL
   LEFT JOIN annual_points a ON a.player_id=e.player_id
   WHERE e.month_start IS NULL
 ), ranked AS (
   SELECT c.player_id,rank() OVER (
     ORDER BY c.result_points DESC,
       CASE WHEN p_period='YEAR' THEN c.accumulated_points END DESC
   ) AS place
   FROM candidates c
   WHERE c.result_points IS NOT NULL AND c.accumulated_points IS NOT NULL
 )
 SELECT c.player_id,r.place,CASE WHEN r.place IS NOT NULL THEN c.result_points END,
        jsonb_build_object('games',c.games,'appearances',c.appearances,'hits',c.hits,
          'homeRuns',c.home_runs,'rbi',c.rbi,'average',c.average)
 FROM candidates c LEFT JOIN ranked r ON r.player_id=c.player_id
 ORDER BY r.place NULLS LAST,c.player_id;
$scores$;
REVOKE ALL ON FUNCTION swl_private.v59_live_batting_scores_by_sector(date,text,text,text,text) FROM PUBLIC, anon, authenticated, service_role;


-- Live ranking is not an award publication. Reuse approved credit/score rules,
-- which read only official games, and compute positions per selected territory.
CREATE FUNCTION public.swl_v59_live_batting_top(
 p_start date,p_period text,p_province text DEFAULT NULL,p_municipality text DEFAULT NULL,p_limit integer DEFAULT 100,p_sector text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE payload jsonb;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'SWL_AWARD_AUTH_REQUIRED' USING ERRCODE='42501'; END IF;
 IF p_sector IS NOT NULL AND (p_province IS NULL OR p_municipality IS NULL OR
   NOT EXISTS(SELECT FROM public.swl_v59_ranking_sectors(p_province,p_municipality) s WHERE s.sector_key=p_sector)) THEN
   RAISE EXCEPTION 'SWL_RANKING_INVALID_SECTOR' USING ERRCODE='22023'; END IF;
 IF p_limit IS NULL OR p_limit NOT IN (5,10,20,50,100) THEN
   RAISE EXCEPTION 'SWL_RANKING_INVALID_LIMIT' USING ERRCODE='22023';
 END IF;
 SELECT jsonb_build_object('state','LIVE','revision',0,'periodStart',p_start,'period',p_period,
   'positions',coalesce(jsonb_agg(jsonb_build_object(
     'place',s.place,'score',s.score,'playerId',s.player_id,
     'name',concat_ws(' ',p.first_name,p.last_name),'photoUrl',profile.photo_url,
     'stats',s.stats) ORDER BY s.place,s.player_id),'[]'::jsonb))
 INTO payload
 FROM swl_private.v59_live_batting_scores_by_sector(p_start,p_period,p_province,p_municipality,p_sector) s
 JOIN public.players p ON p.id=s.player_id
 LEFT JOIN LATERAL public.swl_v59_fan_players(p_player_id=>s.player_id,p_limit=>1) profile ON true
 WHERE s.place BETWEEN 1 AND p_limit AND s.score IS NOT NULL
   AND swl_private.v59_fan_can_list(s.player_id);
 RETURN payload;
END $$;
REVOKE ALL ON FUNCTION public.swl_v59_live_batting_top(date,text,text,text,integer,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_live_batting_top(date,text,text,text,integer,text) TO authenticated;

-- ranking_dinamico_v59/pitcheo.sql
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

-- cierre_v59_doble_avisos/instalacion.sql
SET LOCAL lock_timeout = '5s';

-- Independent of the rescheduling trigger: even if the scheduled hour has
-- already passed, the first game's completion makes the second available.
CREATE FUNCTION swl_private.v59_double_ready_emit(p_first uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE first_game public.swl_live_games%ROWTYPE;
  second_challenge public.swl_v56_challenges%ROWTYPE;
BEGIN
  SELECT g.* INTO first_game FROM public.swl_live_games g
    WHERE g.id=p_first AND g.status IN ('FINAL','OFFICIAL');
  IF NOT FOUND THEN RETURN; END IF;
  SELECT b.* INTO second_challenge
    FROM public.swl_v56_challenges a JOIN public.swl_v56_challenges b
      ON a.swl_double_id=b.swl_double_id AND b.swl_double_number=2
    WHERE a.game_id=p_first AND a.swl_double_number=1 AND a.status='ACCEPTED'
    FOR UPDATE OF b;
  -- Serialize against acceptance even when the second is still pending in
  -- the initial statement snapshot. Do not lock either game row here.
  IF NOT FOUND OR second_challenge.status IS DISTINCT FROM 'ACCEPTED' THEN RETURN; END IF;
  IF second_challenge.game_id IS NOT NULL AND NOT EXISTS(
    SELECT FROM public.swl_live_games g WHERE g.id=second_challenge.game_id
    AND g.status='SCHEDULED' AND g.swl_cancel_requested_by IS NULL)
  THEN RETURN; END IF;
  -- Reuse the existing recipient, preferences and push delivery pipeline.
  -- A single notice per available interval; signing never duplicates it.
  IF EXISTS (SELECT FROM swl_private.v59_notice_inbox n
      WHERE n.challenge_id=second_challenge.id
      AND n.event_key LIKE second_challenge.id::text||':double-ready:%'
      AND n.invalidated_at IS NULL) THEN RETURN; END IF;
  PERFORM swl_private.v59_notice_emit(
    second_challenge.id||':double-ready:'||gen_random_uuid(),'CHANGE',
    'Segundo partido disponible','Finalizó el primer partido de la doble jornada. Consulta Agenda.',
    second_challenge.home_team_id,second_challenge.away_team_id,
    second_challenge.game_id,second_challenge.id);
END $$;

CREATE FUNCTION swl_private.v59_double_ready_game() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF OLD.status NOT IN ('FINAL','OFFICIAL') AND NEW.status IN ('FINAL','OFFICIAL') THEN
    PERFORM swl_private.v59_double_ready_emit(NEW.id);
  ELSIF OLD.status IN ('FINAL','OFFICIAL') AND NEW.status NOT IN ('FINAL','OFFICIAL') THEN
    UPDATE swl_private.v59_notice_inbox n SET invalidated_at=now()
    FROM public.swl_v56_challenges a JOIN public.swl_v56_challenges b
      ON a.swl_double_id=b.swl_double_id AND b.swl_double_number=2
    WHERE a.game_id=NEW.id AND a.swl_double_number=1 AND n.challenge_id=b.id
      AND n.event_key LIKE b.id::text||':double-ready:%' AND n.invalidated_at IS NULL;
  END IF;
  RETURN NEW;
END $$;

CREATE FUNCTION swl_private.v59_double_ready_accept() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE first_id uuid;
BEGIN
  IF NEW.swl_double_number=2 AND NEW.status='ACCEPTED' AND OLD.status IS DISTINCT FROM NEW.status THEN
    SELECT a.game_id INTO first_id FROM public.swl_v56_challenges a
      WHERE a.swl_double_id=NEW.swl_double_id AND a.swl_double_number=1 AND a.status='ACCEPTED';
    IF first_id IS NOT NULL THEN PERFORM swl_private.v59_double_ready_emit(first_id); END IF;
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER swl_v59_double_ready_game AFTER UPDATE OF status ON public.swl_live_games
FOR EACH ROW EXECUTE FUNCTION swl_private.v59_double_ready_game();
CREATE TRIGGER swl_v59_double_ready_accept AFTER UPDATE OF status ON public.swl_v56_challenges
FOR EACH ROW EXECUTE FUNCTION swl_private.v59_double_ready_accept();
REVOKE ALL ON FUNCTION swl_private.v59_double_ready_emit(uuid),
  swl_private.v59_double_ready_game(),swl_private.v59_double_ready_accept()
FROM PUBLIC,anon,authenticated,service_role;

-- cierre_v59_hit_out_tercera/instalacion.sql
SET LOCAL lock_timeout='5s';
DO $guard$
DECLARE target regprocedure:=to_regprocedure('public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb)');
  body text; definition text; old_acl aclitem[]; old_owner oid; old_conf text[];
BEGIN
 SELECT prosrc,proacl,proowner,proconfig INTO body,old_acl,old_owner,old_conf FROM pg_proc WHERE oid=target;
 IF md5(body) IS DISTINCT FROM '86e9921f80b7b718cbe17a3daecf3605' THEN
   RAISE EXCEPTION 'SWL_HIT_OUT_DEPENDENCY_CHANGED'; END IF;
 definition:=pg_get_functiondef(target);
 EXECUTE replace(definition,'d NOT IN (0,-4)','d NOT IN (0,3,-4)');
 IF NOT EXISTS(SELECT FROM pg_proc WHERE oid=target AND md5(prosrc)='cbf1321a26d5a81418eb635a1878d0ed'
   AND proacl IS NOT DISTINCT FROM old_acl AND proowner=old_owner
   AND proconfig IS NOT DISTINCT FROM old_conf AND prosecdef) THEN
   RAISE EXCEPTION 'SWL_HIT_OUT_CONTRACT_CHANGED'; END IF;
END $guard$;
DO $postflight$
DECLARE b record; a record;
BEGIN
 SELECT * INTO b FROM pg_temp.swl_final_before;
 SELECT
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(g)::text),'' ORDER BY g.id),'')) FROM public.swl_live_games g) games,
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(e)::text),'' ORDER BY e.id),'')) FROM public.swl_game_events e) events,
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(p)::text),'' ORDER BY p.id),'')) FROM public.players p) players,
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(t)::text),'' ORDER BY t.id),'')) FROM public.teams t) teams,
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(c)::text),'' ORDER BY c.id),'')) FROM public.swl_v56_challenges c) challenges,
 (SELECT md5(coalesce(string_agg(md5(to_jsonb(n)::text),'' ORDER BY n.id),'')) FROM swl_private.v59_notice_inbox n) notices
 INTO a;
 IF to_jsonb(b) IS DISTINCT FROM to_jsonb(a) THEN RAISE EXCEPTION 'SWL_DATA_CHANGED'; END IF;
 IF has_function_privilege('anon','public.swl_v59_live_batting_top(date,text,text,text,integer,text)','EXECUTE')
 OR has_function_privilege('anon','public.swl_v59_live_pitching_page(date,text,text,text,timestamptz,uuid,text,text)','EXECUTE')
 OR has_function_privilege('authenticated','swl_private.v59_double_ready_emit(uuid)','EXECUTE')
 OR has_table_privilege('authenticated','swl_private.v59_ranking_team_sectors','SELECT')
 OR NOT has_function_privilege('authenticated','public.swl_v59_live_batting_top(date,text,text,text,integer,text)','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.swl_v59_live_pitching_page(date,text,text,text,timestamptz,uuid,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'SWL_PRIVILEGE_MISMATCH'; END IF;
 IF NOT EXISTS(SELECT FROM pg_class WHERE oid='swl_private.v59_ranking_team_sectors'::regclass AND relrowsecurity)
 OR EXISTS(SELECT FROM swl_private.v59_ranking_team_sectors) THEN RAISE EXCEPTION 'SWL_SECTOR_TABLE_UNEXPECTED'; END IF;
 IF (SELECT count(*) FROM pg_trigger WHERE tgname IN ('swl_v59_double_ready_game','swl_v59_double_ready_accept') AND tgenabled<>'D')<>2
 THEN RAISE EXCEPTION 'SWL_TRIGGER_MISSING'; END IF;
END $postflight$;
COMMIT;
