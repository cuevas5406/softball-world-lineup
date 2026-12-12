BEGIN;
SET LOCAL lock_timeout = '5s';

DO $pre$
BEGIN
  IF current_setting('server_version_num')::integer <> 170011
    OR (SELECT md5(prosrc) FROM pg_proc
        WHERE oid='public.swl_v56_record_plate_action(uuid,bigint,text,uuid)'::regprocedure)
      IS DISTINCT FROM 'cfd3ff4b731ba0343bacf24298ee94fe'
    OR (SELECT md5(prosrc) FROM pg_proc
        WHERE oid='public.swl_v56_lock_batting_turn(uuid,bigint)'::regprocedure)
      IS DISTINCT FROM 'c6a5b4bb6b71194fe235c479bf274144'
  THEN RAISE EXCEPTION 'PF83_CONTRATO_DE_MOTOR'; END IF;
END
$pre$;

CREATE FUNCTION public.swl_v59_record_basic_play(
  p_game_id uuid, p_expected_version bigint, p_action text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $play$
DECLARE
  game public.swl_live_games%ROWTYPE;
  team uuid;
  order_number integer;
  lineup jsonb;
  batter uuid;
  pitcher uuid;
BEGIN
  IF p_action IS NULL OR p_action NOT IN ('BALL','STRIKE','OUT','FOUL') THEN
    RAISE EXCEPTION 'PF83_ACCION_NO_ADMITIDA' USING ERRCODE='22023';
  END IF;
  game := public.swl_v56_lock_batting_turn(p_game_id,p_expected_version);
  team := CASE WHEN game.is_top THEN game.away_team_id ELSE game.home_team_id END;
  SELECT l.lineup INTO lineup FROM public.swl_game_lineups l
    WHERE l.game_id=p_game_id AND l.team_id=team;
  SELECT t.next_order INTO order_number FROM public.swl_game_batting_turns t
    WHERE t.game_id=p_game_id AND t.team_id=team;
  SELECT (slot.value->>'player_id')::uuid INTO batter
    FROM jsonb_array_elements(lineup) AS slot(value)
    WHERE coalesce(slot.value->>'order',slot.value->>'batting_order')=coalesce(order_number,1)::text;
  IF batter IS NULL THEN RAISE EXCEPTION 'PF83_TURNO_NO_CONFIRMADO' USING ERRCODE='22023'; END IF;
  IF p_action='FOUL' THEN
    -- Restore the archived 11 behavior: a foul never records the third strike.
    SELECT l.pitcher_id INTO pitcher FROM public.swl_game_lineups l
      WHERE l.game_id=p_game_id AND l.team_id=CASE WHEN game.is_top
        THEN game.home_team_id ELSE game.away_team_id END;
    UPDATE public.swl_live_games SET strikes=least(game.strikes+1,2),
      version=game.version+1,updated_at=now() WHERE id=game.id;
    INSERT INTO public.swl_game_events(game_id,actor_id,batting_team_id,inning,is_top,event_type,event_data,version)
      VALUES(game.id,auth.uid(),team,game.inning,game.is_top,'FOUL',
        jsonb_build_object('batter_id',batter,'plate_appearance_completed',false,
          'pitcher_id',pitcher,'batting_order',coalesce(order_number,1)),game.version+1);
    PERFORM public.swl_v56_accumulate_pitching(game,pitcher,'FOUL');
    PERFORM public.swl_v56_close_after_play(game);
  ELSE
    PERFORM public.swl_v56_record_plate_action(p_game_id,p_expected_version,p_action,batter);
  END IF;
  SELECT * INTO STRICT game FROM public.swl_live_games g WHERE g.id=p_game_id;
  IF game.version <= p_expected_version THEN RAISE EXCEPTION 'PF83_VERSION_NO_CONFIRMADA'; END IF;
  RETURN to_jsonb(game);
END
$play$;

CREATE FUNCTION public.swl_v59_official_roster(p_team_id uuid)
RETURNS TABLE(roster_id uuid,player_id uuid,universal_id text,first_name text,
  last_name text,jersey_number text,primary_position text,secondary_position text,
  photo_url text,is_refuerzo boolean,assigned_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $roster$
BEGIN
  IF auth.uid() IS NULL OR public.swl_can_manage_roster(p_team_id) IS NOT TRUE THEN
    RAISE EXCEPTION 'PF83_ROSTER_ACCESS' USING ERRCODE='42501';
  END IF;
  RETURN QUERY SELECT r.id,p.id,p.universal_id::text,p.first_name::text,p.last_name::text,
    p.jersey_number::text,p.primary_position::text,p.secondary_position::text,p.photo_url::text,
    coalesce(r.is_refuerzo,false),r.assigned_at::timestamptz
  FROM public.rosters r JOIN public.players p ON p.id=r.player_id
  WHERE r.team_id=p_team_id AND r.removed_at IS NULL
  ORDER BY p.last_name,p.first_name,p.id;
END
$roster$;

REVOKE ALL ON FUNCTION public.swl_v59_record_basic_play(uuid,bigint,text),
  public.swl_v59_official_roster(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swl_v59_record_basic_play(uuid,bigint,text),
  public.swl_v59_official_roster(uuid) TO authenticated;
DO $post$
DECLARE signature text;
BEGIN
  FOREACH signature IN ARRAY ARRAY['public.swl_v59_record_basic_play(uuid,bigint,text)',
    'public.swl_v59_official_roster(uuid)'] LOOP
    IF has_function_privilege('anon',signature,'EXECUTE')
      OR has_function_privilege('service_role',signature,'EXECUTE')
      OR NOT has_function_privilege('authenticated',signature,'EXECUTE')
    THEN RAISE EXCEPTION 'PF83_ACL'; END IF;
  END LOOP;
END
$post$;
COMMIT;
