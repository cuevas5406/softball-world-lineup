BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION public.swl_v59_player_hit_leaders();
COMMIT;
