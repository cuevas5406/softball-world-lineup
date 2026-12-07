BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_review_stadium(uuid,boolean,text,text);
DROP FUNCTION public.swl_pf_game_stadium(uuid);
DROP FUNCTION public.swl_pf_send_challenge_at_stadium(uuid,uuid,text,timestamptz,uuid);
-- Conservar el vínculo con los encuentros y el historial de revisión.
COMMIT;
