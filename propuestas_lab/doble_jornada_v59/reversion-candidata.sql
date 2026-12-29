-- Reversión conservadora para una candidata todavía sin jornadas persistidas.
-- Si hay jornadas, no se eliminan vinculaciones ni datos: abortar y diseñar
-- una transición compatible con la evidencia de partidos ya creados.
BEGIN;
DO $$
BEGIN
  IF EXISTS (SELECT FROM swl_private.v59_double_request)
    OR EXISTS (SELECT FROM public.swl_v56_challenges WHERE swl_double_id IS NOT NULL) THEN
    RAISE EXCEPTION 'DOUBLE_ROLLBACK_PRESERVE_EXISTING_JOURNEYS';
  END IF;
END $$;
DROP TRIGGER swl_v59_double_start_guard ON public.swl_live_games;
DROP TRIGGER swl_v59_double_accept_release ON public.swl_v56_challenges;
DROP TRIGGER swl_v59_double_early_release ON public.swl_live_games;
DROP FUNCTION swl_private.v59_double_start_guard();
DROP FUNCTION swl_private.v59_double_accept_release();
DROP FUNCTION swl_private.v59_double_early_release();
DROP FUNCTION public.swl_v59_send_double_challenge(uuid,uuid,uuid,timestamptz,text,uuid);
DROP TABLE swl_private.v59_double_request;
DROP INDEX public.swl_double_slot_unique;
ALTER TABLE public.swl_v56_challenges DROP CONSTRAINT swl_double_number_valid,
  DROP COLUMN swl_double_auto_previous_at, DROP COLUMN swl_double_auto_released_at,
  DROP COLUMN swl_double_number, DROP COLUMN swl_double_id;
COMMIT;
