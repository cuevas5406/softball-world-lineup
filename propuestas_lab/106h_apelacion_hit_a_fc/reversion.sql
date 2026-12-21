BEGIN;
SET LOCAL lock_timeout='5s';
LOCK TABLE public.swl_game_events IN ACCESS EXCLUSIVE MODE;
DO $guard$
BEGIN
 IF EXISTS(SELECT 1 FROM public.swl_game_events WHERE event_type='BASE_APPEAL' AND event_data->>'appeal_classification'='HIT_TO_FC')
 THEN RAISE EXCEPTION 'PF106H_HISTORICAL_REVERSION_BLOCKED'; END IF;
END $guard$;
DROP FUNCTION swl_private.pf106h_undo_force_hit_to_fc(uuid,bigint);
DROP FUNCTION swl_private.pf106h_apply_force_hit_to_fc(uuid,bigint,integer,integer,boolean,boolean,boolean,boolean);
COMMIT;
