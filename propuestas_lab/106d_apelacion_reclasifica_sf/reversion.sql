-- Remove only the candidate private entrypoint, not the audit or projections.
BEGIN;
SET LOCAL lock_timeout='5s';
LOCK TABLE public.swl_game_events IN ACCESS EXCLUSIVE MODE;
DO $guard$
BEGIN
 IF EXISTS(SELECT 1 FROM public.swl_game_events WHERE event_type='BASE_APPEAL' AND event_data->>'appeal_classification'='SF_TO_AB')
 THEN RAISE EXCEPTION 'PF106D_HISTORICAL_REVERSION_BLOCKED'; END IF;
END $guard$;
DROP FUNCTION swl_private.pf106d_apply_sf_to_ab(uuid,bigint,integer,integer,text,boolean,boolean,boolean);
COMMIT;
