CREATE ROLE anon;
CREATE ROLE authenticated;
CREATE ROLE service_role;
CREATE SCHEMA auth;
CREATE SCHEMA swl_private;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
CREATE TABLE public.players(id uuid PRIMARY KEY, first_name text, last_name text);
CREATE TABLE public.swl_live_games(
  id uuid PRIMARY KEY, status text, created_at timestamptz, version bigint,
  home_team_id uuid, away_team_id uuid, home_runs integer, away_runs integer
);
CREATE TABLE public.swl_game_events(game_id uuid, version bigint, batting_team_id uuid, event_type text, event_data jsonb);
CREATE TABLE swl_private.v59_fan_adult_authorization(player_id uuid, revoked_at timestamptz);
CREATE TABLE swl_private.v59_public_player(player_id uuid, listed boolean);

CREATE OR REPLACE FUNCTION swl_private.game_batting(p_game uuid, p_player uuid DEFAULT NULL::uuid)
 RETURNS TABLE(player_id uuid, team_id uuid, ab bigint, h bigint, doubles bigint, triples bigint, hr bigint, rbi bigint, bb bigint, k bigint, sf bigint, r bigint)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  with official_game as (
    select * from public.swl_live_games where id=p_game and status='OFFICIAL'
  ), active_events as (
    select e.* from public.swl_game_events e join official_game g on g.id=e.game_id
    where e.version <= g.version
      and e.batting_team_id in (g.home_team_id,g.away_team_id)
      and not exists (select 1 from public.swl_game_events correction
        where correction.game_id=e.game_id and correction.event_type='UNDO_OUT'
          and correction.version <= g.version
          and correction.event_data->>'reverts_version'=e.version::text)
  ), batting as (
    select p.id as player_id,e.batting_team_id as team_id,
      count(*) filter(where event_type in ('HIT','ERROR','DOUBLE_PLAY','OUT')
         or (event_type='STRIKE' and event_data->>'plate_appearance_completed'='true')
         or (event_type='COMPOUND_OUT' and event_data->>'ab'='1')) as ab,
      count(*) filter(where event_type='HIT') as h,
      count(*) filter(where event_type='HIT' and event_data->>'batter_base'='2') as doubles,
      count(*) filter(where event_type='HIT' and event_data->>'batter_base'='3') as triples,
      count(*) filter(where event_type='HIT' and event_data->>'batter_base'='4') as hr,
      case when count(*) filter (where credit.rbi is null and event_type in
          ('HIT','BALL','SACRIFICE_FLY','COMPOUND_OUT')) = 0
        then coalesce(sum(credit.rbi),0)::bigint end as rbi,
      count(*) filter(where event_type='BALL' and event_data->>'plate_appearance_completed'='true') as bb,
      count(*) filter(where event_type='STRIKE' and event_data->>'plate_appearance_completed'='true') as k,
      count(*) filter(where event_type='SACRIFICE_FLY' or (event_type='COMPOUND_OUT' and event_data->>'sf'='1')) as sf
    from active_events e
    join public.players p on p.id::text=e.event_data->>'batter_id'
    cross join lateral (
      select coalesce(
        case when jsonb_typeof(e.event_data->'rbi')='number'
          and e.event_data->>'rbi' ~ '^[0-4]$' then (e.event_data->>'rbi')::int end,
        case when jsonb_typeof(e.event_data->'rbis')='number'
          and e.event_data->>'rbis' ~ '^[0-4]$' then (e.event_data->>'rbis')::int end,
        case when e.event_data->>'runs'='0' then 0 end
      ) as rbi
    ) credit
    where (p_player is null or p.id=p_player)
      and (event_type in ('HIT','ERROR','DOUBLE_PLAY','OUT','SACRIFICE_FLY','COMPOUND_OUT')
        or (event_type in ('STRIKE','BALL') and event_data->>'plate_appearance_completed'='true'))
    group by p.id,e.batting_team_id
  ), runs_by_player as (
    select p.id as player_id,e.batting_team_id as team_id,count(*) as runs
    from active_events e
    cross join lateral (
      select distinct value as player_id
      from jsonb_array_elements_text(case
        when jsonb_typeof(e.event_data->'scoring_player_ids')='array'
          then e.event_data->'scoring_player_ids'
        else '[]'::jsonb end)
    ) scorer
    join public.players p on p.id::text=scorer.player_id
    where e.event_type in ('HIT','ERROR','BALL','RUNNER_MOVE','SACRIFICE_FLY','COMPOUND_OUT')
    group by p.id,e.batting_team_id
  ), team_totals as (
    select team_id,sum(runs) as attributed_runs from runs_by_player group by team_id
  )
  select coalesce(b.player_id,r.player_id),coalesce(b.team_id,r.team_id),
    coalesce(b.ab,0),coalesce(b.h,0),coalesce(b.doubles,0),coalesce(b.triples,0),
    coalesce(b.hr,0),case when b.player_id is null then 0 else b.rbi end,coalesce(b.bb,0),coalesce(b.k,0),coalesce(b.sf,0),
    case when coalesce(t.attributed_runs,0) =
      case when coalesce(b.team_id,r.team_id)=g.home_team_id then g.home_runs else g.away_runs end
      then coalesce(r.runs,0) end
  from batting b full join runs_by_player r using (player_id,team_id)
  cross join official_game g
  left join team_totals t on t.team_id=coalesce(b.team_id,r.team_id)
  where p_player is null or coalesce(b.player_id,r.player_id)=p_player;
$function$;

CREATE FUNCTION swl_private.v59_fan_can_list(p_player uuid) RETURNS boolean
LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $eligibility$
  SELECT EXISTS (SELECT FROM swl_private.v59_fan_adult_authorization a
    WHERE a.player_id=p_player AND a.revoked_at IS NULL)
    AND NOT EXISTS (SELECT FROM swl_private.v59_public_player v
      WHERE v.player_id=p_player AND NOT v.listed)
$eligibility$;
REVOKE ALL ON FUNCTION swl_private.v59_fan_can_list(uuid) FROM PUBLIC, anon, authenticated, service_role;

INSERT INTO public.players
SELECT ('00000000-0000-0000-0000-' || lpad(i::text,12,'0'))::uuid, 'Pelotero', chr(64+i)
FROM generate_series(1,5) i;
INSERT INTO swl_private.v59_fan_adult_authorization(player_id)
SELECT id FROM public.players WHERE last_name <> 'E';
INSERT INTO swl_private.v59_public_player
SELECT id,false FROM public.players WHERE last_name = 'D';
INSERT INTO public.swl_live_games
SELECT ('10000000-0000-0000-0000-' || lpad(i::text,12,'0'))::uuid,
       CASE WHEN i=2 THEN 'FINAL' ELSE 'OFFICIAL' END,
       ((date_trunc('year',now() AT TIME ZONE 'America/Santo_Domingo')
         + CASE WHEN i=3 THEN interval '-1 second' ELSE interval '0' END)
         AT TIME ZONE 'America/Santo_Domingo'),
       100,'20000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000002',0,0
FROM generate_series(1,3) i;
INSERT INTO public.swl_game_events
SELECT g.id, row_number() OVER (PARTITION BY g.id ORDER BY p.id,n),
       g.home_team_id,'HIT',
       jsonb_build_object('batter_id',p.id,'batter_base',CASE WHEN p.last_name='A' AND n=1 THEN 4 ELSE 1 END,
                          'runs',0,'rbi',0)
FROM public.swl_live_games g CROSS JOIN public.players p
CROSS JOIN LATERAL generate_series(1, CASE p.last_name WHEN 'A' THEN 3 WHEN 'B' THEN 2 WHEN 'C' THEN 1 ELSE 4 END) n;
INSERT INTO public.swl_game_events
SELECT id,100,home_team_id,'UNDO_OUT','{"reverts_version":3}'::jsonb
FROM public.swl_live_games WHERE status='OFFICIAL';

UPDATE public.swl_live_games SET created_at=created_at+interval '1 second'
WHERE id='10000000-0000-0000-0000-000000000003';
INSERT INTO public.swl_game_events
SELECT g.id,x.version,g.home_team_id,x.kind,
       jsonb_build_object('batter_id',x.batter,'runs',0,'rbi',0,'plate_appearance_completed',true)
FROM public.swl_live_games g CROSS JOIN (VALUES
 (97,'BALL','00000000-0000-0000-0000-000000000001'),
 (98,'SACRIFICE_FLY','00000000-0000-0000-0000-000000000002')
) x(version,kind,batter)
WHERE g.id='10000000-0000-0000-0000-000000000003';

ALTER TABLE public.players ADD COLUMN universal_id text, ADD COLUMN jersey_number integer,
  ADD COLUMN primary_position text, ADD COLUMN secondary_position text;
ALTER TABLE swl_private.v59_fan_adult_authorization ADD COLUMN approved_photo_url text;
CREATE TABLE public.teams(id uuid PRIMARY KEY, name text);
CREATE TABLE public.rosters(player_id uuid, team_id uuid, removed_at timestamptz);
UPDATE public.players SET last_name='Duplicado' WHERE last_name IN ('A','B');
UPDATE swl_private.v59_fan_adult_authorization SET approved_photo_url='https://example.com/jugador-a.png'
WHERE player_id='00000000-0000-0000-0000-000000000001';
UPDATE swl_private.v59_fan_adult_authorization SET approved_photo_url='https://example.com/oculto.png'
WHERE player_id='00000000-0000-0000-0000-000000000004';

CREATE FUNCTION public.swl_v59_fan_players(
  p_term text DEFAULT NULL, p_player_id uuid DEFAULT NULL, p_team_id uuid DEFAULT NULL,
  p_limit integer DEFAULT 25, p_offset integer DEFAULT 0
)
RETURNS TABLE (id uuid, name text, code text, number text, primary_position text,
  secondary_position text, photo_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $directory$
  WITH query AS (SELECT lower(btrim(coalesce(p_term,''))) term)
  SELECT p.id,concat_ws(' ',p.first_name,p.last_name),p.universal_id::text,
    p.jersey_number::text,p.primary_position::text,p.secondary_position::text,a.approved_photo_url
  FROM public.players p
  JOIN swl_private.v59_fan_adult_authorization a ON a.player_id=p.id
  CROSS JOIN query q
  WHERE auth.uid() IS NOT NULL AND swl_private.v59_fan_can_list(p.id)
    AND (p_player_id IS NULL OR p.id=p_player_id)
    AND (p_team_id IS NULL OR EXISTS (SELECT FROM public.rosters r WHERE r.player_id=p.id
      AND r.team_id=p_team_id AND r.removed_at IS NULL))
    AND (p_player_id IS NOT NULL OR p_team_id IS NOT NULL OR length(q.term) BETWEEN 2 AND 100)
    AND (q.term='' OR (length(q.term) BETWEEN 2 AND 100 AND (
      CASE WHEN q.term ~ '^(swl-)?[0-9]+$'
        THEN lower(p.universal_id::text)=CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END
        ELSE strpos(lower(concat_ws(' ',p.first_name,p.last_name)),q.term)>0 END
      OR EXISTS (SELECT FROM public.rosters r JOIN public.teams t ON t.id=r.team_id
        WHERE r.player_id=p.id AND r.removed_at IS NULL
          AND (p_team_id IS NULL OR t.id=p_team_id)
          AND (CASE WHEN q.term ~ '^(swl-)?[0-9]+$'
            THEN lower(to_jsonb(t)->>'team_code')=CASE WHEN left(q.term,4)='swl-' THEN q.term ELSE 'swl-'||q.term END
            ELSE strpos(lower(t.name),q.term)>0 END)))))
  ORDER BY lower(concat_ws(' ',p.first_name,p.last_name)),p.id
  LIMIT greatest(1,least(coalesce(p_limit,25),50)) OFFSET greatest(coalesce(p_offset,0),0)
$directory$;


BEGIN;
SET LOCAL lock_timeout = '5s';

-- Candidato. Requiere autorización de ensayo o instalación.
DO $dependencies$
BEGIN
  IF to_regprocedure('swl_private.game_batting(uuid,uuid)') IS NULL
     OR to_regprocedure('swl_private.v59_fan_can_list(uuid)') IS NULL
  THEN
    RAISE EXCEPTION 'SWL_RANKING_DEPENDENCY_MISSING';
  END IF;
END;
$dependencies$;

CREATE FUNCTION public.swl_v59_player_average_leaders()
RETURNS TABLE (place bigint, name text, hits bigint, home_runs bigint, at_bats bigint, appearances bigint, games bigint, average numeric)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $ranking$
  WITH period AS (
    SELECT date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') AS starts
    WHERE auth.uid() IS NOT NULL
  ), totals AS (
    SELECT batting.player_id, sum(batting.h)::bigint AS hits,
           sum(batting.hr)::bigint AS home_runs, sum(batting.ab)::bigint AS at_bats,
           sum(batting.ab + batting.bb + batting.sf)::bigint AS appearances,
           count(DISTINCT g.id) AS games
    FROM period p
    JOIN public.swl_live_games g ON g.status = 'OFFICIAL'
      AND g.created_at >= (p.starts AT TIME ZONE 'America/Santo_Domingo')
      AND g.created_at < ((p.starts + interval '1 year') AT TIME ZONE 'America/Santo_Domingo')
    CROSS JOIN LATERAL swl_private.game_batting(g.id, NULL::uuid) batting
    WHERE batting.ab + batting.bb + batting.sf > 0
    GROUP BY batting.player_id
    HAVING sum(batting.ab) > 0
       AND sum(batting.ab + batting.bb + batting.sf) * 2 >= 5 * count(DISTINCT g.id)
  ), listed AS (
    SELECT t.player_id, concat_ws(' ', p.first_name, p.last_name) AS name,
           t.hits, t.home_runs, t.at_bats, t.appearances, t.games,
           t.hits::numeric / t.at_bats AS average
    FROM totals t
    JOIN public.players p ON p.id = t.player_id
    WHERE swl_private.v59_fan_can_list(t.player_id)
  )
  SELECT rank() OVER (ORDER BY l.average DESC), l.name, l.hits, l.home_runs,
         l.at_bats, l.appearances, l.games, l.average
  FROM listed l
  ORDER BY l.average DESC, l.at_bats DESC, l.name, l.player_id
  LIMIT 20;
$ranking$;

REVOKE ALL ON FUNCTION public.swl_v59_player_average_leaders()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_player_average_leaders() TO authenticated;
COMMIT;

ALTER TABLE public.teams ADD COLUMN province text;
INSERT INTO public.teams (id,name,province) VALUES
 ('20000000-0000-0000-0000-000000000001','Equipo Santiago',' Santiago '),
 ('20000000-0000-0000-0000-000000000003','Equipo La Vega','La Vega');
UPDATE public.swl_live_games SET home_team_id='20000000-0000-0000-0000-000000000003'
WHERE id='10000000-0000-0000-0000-000000000003';
UPDATE public.swl_game_events SET batting_team_id='20000000-0000-0000-0000-000000000003'
WHERE game_id='10000000-0000-0000-0000-000000000003';
INSERT INTO public.swl_game_events
SELECT id,96,home_team_id,'BALL',
 '{"batter_id":"00000000-0000-0000-0000-000000000001","runs":0,"rbi":0,"plate_appearance_completed":true}'::jsonb
FROM public.swl_live_games WHERE id='10000000-0000-0000-0000-000000000001';

UPDATE public.teams SET province=' Santo Domingo Oeste ' WHERE id='20000000-0000-0000-0000-000000000001';
UPDATE public.teams SET province='Santo Domingo' WHERE id='20000000-0000-0000-0000-000000000003';
INSERT INTO public.teams (id,name,province) VALUES
 ('20000000-0000-0000-0000-000000000002','Equipo Santiago','Santiago');
BEGIN;
SET LOCAL lock_timeout = '5s';

-- Candidato. Requiere autorización de ensayo o instalación.
DO $dependencies$
BEGIN
  IF to_regprocedure('swl_private.game_batting(uuid,uuid)') IS NULL
     OR to_regprocedure('swl_private.v59_fan_can_list(uuid)') IS NULL
     OR to_regprocedure('public.swl_v59_fan_players(text,uuid,uuid,integer,integer)') IS NULL
  THEN
    RAISE EXCEPTION 'SWL_RANKING_DEPENDENCY_MISSING';
  END IF;
END;
$dependencies$;

CREATE FUNCTION public.swl_v59_player_average_by_province(p_province text)
RETURNS TABLE (place bigint, name text, hits bigint, home_runs bigint, at_bats bigint, appearances bigint, games bigint, average numeric, player_id uuid, photo_url text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $ranking$
  WITH period AS (
    SELECT date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo') AS starts
    WHERE auth.uid() IS NOT NULL AND nullif(btrim(p_province),'') IS NOT NULL
  ), totals AS (
    SELECT batting.player_id, sum(batting.h)::bigint AS hits,
           sum(batting.hr)::bigint AS home_runs, sum(batting.ab)::bigint AS at_bats,
           sum(batting.ab + batting.bb + batting.sf)::bigint AS appearances,
           count(DISTINCT g.id) AS games
    FROM period p
    JOIN public.swl_live_games g ON g.status = 'OFFICIAL'
      AND g.created_at >= (p.starts AT TIME ZONE 'America/Santo_Domingo')
      AND g.created_at < ((p.starts + interval '1 year') AT TIME ZONE 'America/Santo_Domingo')
    CROSS JOIN LATERAL swl_private.game_batting(g.id, NULL::uuid) batting
    JOIN public.teams represented ON represented.id = batting.team_id
      AND lower(btrim(represented.province::text)) = lower(btrim(p_province))
    WHERE batting.ab + batting.bb + batting.sf > 0
    GROUP BY batting.player_id
    HAVING sum(batting.ab) > 0
       AND sum(batting.ab + batting.bb + batting.sf) * 2 >= 5 * count(DISTINCT g.id)
  ), listed AS (
    SELECT t.player_id, concat_ws(' ', p.first_name, p.last_name) AS name,
           t.hits, t.home_runs, t.at_bats, t.appearances, t.games,
           t.hits::numeric / t.at_bats AS average
    FROM totals t
    JOIN public.players p ON p.id = t.player_id
    WHERE swl_private.v59_fan_can_list(t.player_id)
  ), ranked AS MATERIALIZED (
    SELECT rank() OVER (ORDER BY l.average DESC) AS place, l.*
    FROM listed l
    ORDER BY l.average DESC, l.at_bats DESC, l.name, l.player_id
    LIMIT 20
  )
  SELECT r.place, r.name, r.hits, r.home_runs, r.at_bats, r.appearances,
         r.games, r.average, r.player_id, profile.photo_url
  FROM ranked r
  LEFT JOIN LATERAL public.swl_v59_fan_players(
    p_player_id => r.player_id, p_limit => 1
  ) profile ON true
  ORDER BY r.average DESC, r.at_bats DESC, r.name, r.player_id;
$ranking$;

REVOKE ALL ON FUNCTION public.swl_v59_player_average_by_province(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_player_average_by_province(text) TO authenticated;

CREATE FUNCTION public.swl_v59_ranking_provinces()
RETURNS TABLE (province text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $provinces$
  SELECT min(btrim(t.province::text)) AS province
  FROM public.teams t
  WHERE auth.uid() IS NOT NULL
    AND nullif(btrim(t.province::text), '') IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.swl_live_games g
      WHERE g.status = 'OFFICIAL'
        AND t.id IN (g.home_team_id,g.away_team_id)
        AND date_trunc('year', g.created_at AT TIME ZONE 'America/Santo_Domingo') =
            date_trunc('year', now() AT TIME ZONE 'America/Santo_Domingo')
    )
  GROUP BY lower(btrim(t.province::text))
  ORDER BY province;
$provinces$;
REVOKE ALL ON FUNCTION public.swl_v59_ranking_provinces()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_ranking_provinces() TO authenticated;
COMMIT;
