BEGIN;
SET LOCAL lock_timeout = '5s';

DROP FUNCTION public.swl_v59_player_hits_by_province(text);
DROP FUNCTION public.swl_v59_player_home_runs_by_province(text);
DROP FUNCTION public.swl_v59_player_rbi_by_province(text);
COMMIT;
