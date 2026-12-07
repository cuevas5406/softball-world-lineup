BEGIN;
SET LOCAL lock_timeout = '5s';
DROP TRIGGER swl_v59_credit_catcher_on_strikeout ON public.swl_game_events;
DROP FUNCTION swl_private.v59_credit_catcher_on_strikeout();
-- Preserve credits already recorded.
COMMIT;
