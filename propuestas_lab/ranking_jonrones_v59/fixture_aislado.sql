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

UPDATE public.swl_game_events
SET event_data = jsonb_set(event_data, '{batter_base}', '4')
WHERE version=4 AND event_type='HIT';
UPDATE public.swl_live_games SET version=200
WHERE id='10000000-0000-0000-0000-000000000001';
INSERT INTO public.players
SELECT ('00000000-0000-0000-0001-' || lpad(i::text,12,'0'))::uuid, 'Bateador', i::text
FROM generate_series(1,21) i;
INSERT INTO swl_private.v59_fan_adult_authorization(player_id)
SELECT id FROM public.players WHERE first_name='Bateador';
INSERT INTO public.swl_game_events
SELECT g.id,100+row_number() OVER (ORDER BY p.id,n),g.home_team_id,'HIT',
       jsonb_build_object('batter_id',p.id,'batter_base',1,'runs',0,'rbi',0)
FROM public.swl_live_games g CROSS JOIN public.players p CROSS JOIN generate_series(1,4) n
WHERE g.id='10000000-0000-0000-0000-000000000001' AND p.first_name='Bateador';
