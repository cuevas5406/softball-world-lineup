-- PROPUESTA LAB. No ejecutar sin autorización expresa.
BEGIN;
CREATE FUNCTION public.swl_v58_confirmed_schedule()
RETURNS TABLE(game_id uuid, scheduled_at timestamptz, stadium text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
 SELECT DISTINCT ON (g.id) g.id, c.scheduled_at, c.stadium::text
 FROM public.swl_live_games g
 JOIN public.swl_v56_challenges c ON c.game_id = g.id
 WHERE auth.uid() IS NOT NULL
   AND g.status = 'SCHEDULED' AND c.status = 'ACCEPTED'
 ORDER BY g.id, c.scheduled_at DESC NULLS LAST
$$;
REVOKE ALL ON FUNCTION public.swl_v58_confirmed_schedule() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.swl_v58_confirmed_schedule() TO authenticated;
DO $$
BEGIN
 IF has_function_privilege('anon','public.swl_v58_confirmed_schedule()','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.swl_v58_confirmed_schedule()','EXECUTE')
 THEN RAISE EXCEPTION 'SCHEDULE_PRIVILEGES_INVALID'; END IF;
END $$;
-- Pendiente: pruebas aisladas con identidades independientes y fixtures
-- de retos aceptados, pendientes, rechazados y partidos cancelados.
-- No instalar esta propuesta hasta completar dichas pruebas.
ROLLBACK;
