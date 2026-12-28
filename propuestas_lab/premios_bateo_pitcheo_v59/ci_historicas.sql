BEGIN;
SET LOCAL lock_timeout='5s';
DO $preflight$
BEGIN
 IF (SELECT md5(p.prosrc) FROM pg_proc p WHERE p.oid=to_regprocedure('swl_private.game_batting(uuid,uuid)'))
    IS DISTINCT FROM 'e8cea30f6db71e51dbfa9912e4852696'
 THEN RAISE EXCEPTION 'SWL_RBI_BASELINE_CHANGED'; END IF;
END
$preflight$;

CREATE FUNCTION swl_private.v59_game_batting_rbi(
 p_kind text,p_data jsonb,p_allow_hr_recovery boolean
) RETURNS integer
LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path = ''
AS $credit$
 SELECT CASE
  WHEN jsonb_typeof(p_data->'rbi')='number' AND p_data->>'rbi' ~ '^[0-4]$'
    THEN (p_data->>'rbi')::integer
  WHEN jsonb_typeof(p_data->'rbis')='number' AND p_data->>'rbis' ~ '^[0-4]$'
    THEN (p_data->>'rbis')::integer
  WHEN p_kind='HIT' AND p_data->>'batter_base'='4' THEN
    CASE WHEN p_allow_hr_recovery AND p_data->>'runs' ~ '^[1-4]$' THEN (p_data->>'runs')::integer END
  WHEN p_data->>'runs'='0' THEN 0
 END;
$credit$;
REVOKE ALL ON FUNCTION swl_private.v59_game_batting_rbi(text,jsonb,boolean)
FROM PUBLIC, anon, authenticated, service_role;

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
         or (event_type='STRIKE' and event_data->>'plate_appearance_completed'='true')) as ab,
      count(*) filter(where event_type='HIT') as h,
      count(*) filter(where event_type='HIT' and event_data->>'batter_base'='2') as doubles,
      count(*) filter(where event_type='HIT' and event_data->>'batter_base'='3') as triples,
      count(*) filter(where event_type='HIT' and event_data->>'batter_base'='4') as hr,
      case when count(*) filter (where credit.rbi is null and event_type in
          ('HIT','BALL','SACRIFICE_FLY')) = 0
        then coalesce(sum(credit.rbi),0)::bigint end as rbi,
      count(*) filter(where event_type='BALL' and event_data->>'plate_appearance_completed'='true') as bb,
      count(*) filter(where event_type='STRIKE' and event_data->>'plate_appearance_completed'='true') as k,
      count(*) filter(where event_type='SACRIFICE_FLY') as sf
    from active_events e
    join public.players p on p.id::text=e.event_data->>'batter_id'
    cross join lateral (
      select swl_private.v59_game_batting_rbi(
        e.event_type,e.event_data,
        NOT EXISTS (
          SELECT FROM public.swl_game_events appeal
          WHERE appeal.game_id=e.game_id AND appeal.version<=(SELECT version FROM official_game)
            AND appeal.event_type IN ('BASE_APPEAL','UNDO_APPEAL')
        )
      ) as rbi
    ) credit
    where (p_player is null or p.id=p_player)
      and (event_type in ('HIT','ERROR','DOUBLE_PLAY','OUT','SACRIFICE_FLY')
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
    where e.event_type in ('HIT','ERROR','BALL','RUNNER_MOVE','SACRIFICE_FLY')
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
COMMIT;
