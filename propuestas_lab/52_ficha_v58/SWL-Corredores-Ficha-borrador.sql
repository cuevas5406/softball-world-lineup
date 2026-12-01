-- Propuesta de ensayo: no instalar sin autorización expresa.
BEGIN;
CREATE FUNCTION public.swl_v58_runner_card(p_game_id uuid, p_version bigint, p_base integer)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT jsonb_build_object(
    'player_id', p.id, 'universal_id', p.universal_id,
    'first_name', p.first_name, 'last_name', p.last_name,
    'jersey_number', p.jersey_number, 'game_version', r.game_version,
    'team_id', CASE WHEN g.is_top THEN g.away_team_id ELSE g.home_team_id END)
  FROM public.swl_v56_runner_identity r
  JOIN public.swl_live_games g ON g.id=r.game_id
  JOIN public.players p ON p.id=CASE p_base
    WHEN 1 THEN r.first_player_id WHEN 2 THEN r.second_player_id
    WHEN 3 THEN r.third_player_id END
  WHERE auth.uid() IS NOT NULL AND p_base IN (1,2,3)
    AND g.id=p_game_id AND g.status='IN_PROGRESS'
    AND g.version=p_version AND r.game_version=p_version;
$function$;
REVOKE ALL ON FUNCTION public.swl_v58_runner_card(uuid,bigint,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v58_runner_card(uuid,bigint,integer) TO authenticated;
DO $check$
BEGIN
  IF has_function_privilege('anon','public.swl_v58_runner_card(uuid,bigint,integer)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.swl_v58_runner_card(uuid,bigint,integer)','EXECUTE')
  THEN RAISE EXCEPTION 'RUNNER_CARD_ACL_INVALID'; END IF;
END;
$check$;
ROLLBACK;
