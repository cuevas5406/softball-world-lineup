BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_replace_my_player_photo(text,text);
-- Preserve all objects and the historical path guard.
COMMIT;
