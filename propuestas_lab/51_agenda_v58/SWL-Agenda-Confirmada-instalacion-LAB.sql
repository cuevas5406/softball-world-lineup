-- Propuesta de instalación para LAB. Requiere autorización expresa.
BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE FUNCTION public.swl_v58_confirmed_schedule()
RETURNS TABLE (
  challenge_id uuid,
  game_id uuid,
  home_team_id uuid,
  away_team_id uuid,
  scheduled_at timestamptz,
  stadium text
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $schedule$
  SELECT c.id, c.game_id, c.home_team_id, c.away_team_id, c.scheduled_at, c.stadium::text
  FROM public.swl_v56_challenges AS c
  LEFT JOIN public.swl_live_games AS g ON g.id = c.game_id
  WHERE (SELECT auth.uid()) IS NOT NULL
    AND c.status = 'ACCEPTED'
    AND c.away_team_id IS NOT NULL
    AND (c.game_id IS NULL OR g.status = 'SCHEDULED')
  ORDER BY c.scheduled_at, c.id
$schedule$;

REVOKE ALL ON FUNCTION public.swl_v58_confirmed_schedule() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v58_confirmed_schedule() TO authenticated;

DO $validate$
BEGIN
  IF has_function_privilege('anon', 'public.swl_v58_confirmed_schedule()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.swl_v58_confirmed_schedule()', 'EXECUTE') THEN
    RAISE EXCEPTION 'SCHEDULE_PRIVILEGES_INVALID';
  END IF;
  IF auth.uid() IS NULL AND EXISTS (SELECT FROM public.swl_v58_confirmed_schedule()) THEN
    RAISE EXCEPTION 'SCHEDULE_VISIBLE_WITHOUT_ACCOUNT';
  END IF;
END;
$validate$;

COMMIT;
