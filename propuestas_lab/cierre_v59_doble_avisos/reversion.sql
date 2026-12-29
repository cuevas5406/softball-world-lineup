BEGIN;
DROP TRIGGER swl_v59_double_ready_accept ON public.swl_v56_challenges;
DROP TRIGGER swl_v59_double_ready_game ON public.swl_live_games;
DROP FUNCTION swl_private.v59_double_ready_accept();
DROP FUNCTION swl_private.v59_double_ready_game();
DROP FUNCTION swl_private.v59_double_ready_emit(uuid);
COMMIT;
