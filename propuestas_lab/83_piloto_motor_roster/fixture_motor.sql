-- Huellas del cuerpo cotejadas por instalacion.sql. Solo para loopback.
CREATE FUNCTION public.swl_v56_lock_batting_turn(p_game_id uuid,p_expected_version bigint)
RETURNS public.swl_live_games LANGUAGE plpgsql SET search_path='' AS $body$
DECLARE
 g public.swl_live_games%rowtype;
 actor uuid := auth.uid();
 batting_team uuid;
BEGIN
 SELECT * INTO g FROM public.swl_live_games WHERE id=p_game_id FOR UPDATE;
 IF NOT FOUND OR actor IS NULL OR g.is_top IS NULL OR g.home_manager_id IS NULL
 OR g.away_manager_id IS NULL OR g.home_manager_id=g.away_manager_id
 OR g.home_team_id IS NULL OR g.away_team_id IS NULL OR g.home_team_id=g.away_team_id
 OR (CASE WHEN g.is_top THEN g.away_manager_id ELSE g.home_manager_id END) IS DISTINCT FROM actor THEN
  RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='Solo anota el mánager del equipo al bate.';
 END IF;
 batting_team := CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END;
 IF public.swl_can_manage_roster(batting_team) IS DISTINCT FROM true THEN
  RAISE EXCEPTION USING ERRCODE='42501', MESSAGE='La autorización del equipo ya no está vigente.';
 END IF;
 IF g.status::text IS DISTINCT FROM 'IN_PROGRESS' OR g.version IS DISTINCT FROM p_expected_version THEN
  RAISE EXCEPTION 'El partido o la versión cambió antes de anotar.';
 END IF;
 RETURN g;
END; $body$;
CREATE FUNCTION public.swl_v56_record_plate_action(p_game_id uuid,p_expected_version bigint,p_action text,p_batter_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $body$
declare
  g public.swl_live_games%rowtype;
  pitcher uuid;
  result jsonb;
begin
  g := public.swl_v56_lock_batting_turn(p_game_id, p_expected_version);
  if p_action is null or p_action not in ('BALL','STRIKE','OUT') then raise exception 'Jugada inválida.'; end if;
  select pitcher_id into pitcher from public.swl_game_lineups where game_id = p_game_id
    and team_id = (case when g.is_top then g.home_team_id else g.away_team_id end);
  result := public.swl_v53_record_plate_action(p_game_id => p_game_id, p_expected_version => p_expected_version,
      p_action => p_action, p_batter_id => p_batter_id);
  perform public.swl_v56_track_base_players(g,p_action,p_batter_id,null,null,null,null);
  if p_action = 'BALL' and g.balls = 3 then
    perform public.swl_v57_attach_scoring_players(g, 'BALL',
      case when public.swl_v56_base_occupancy(g.bases_state) = array[true,true,true]
        then array[g.swl_base_players[3]] else array[]::uuid[] end);
  end if;
  perform public.swl_v56_accumulate_pitching(g, pitcher, p_action);
  perform public.swl_v56_close_after_play(g);
  return result;
end;
$body$;
