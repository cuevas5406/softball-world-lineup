BEGIN;
DROP TRIGGER pf_challenge_cancel_notice ON swl_private.pf_challenge_cancel_audit;
DROP FUNCTION swl_private.pf_challenge_cancel_notice();
SET LOCAL lock_timeout='5s';
-- No retirar la protección si hay solicitudes sin resolver.
DO $$ BEGIN
 IF EXISTS(SELECT FROM swl_private.pf_challenge_cancel WHERE state='PENDING')
 THEN RAISE EXCEPTION 'PF_CANCEL_PENDING'; END IF;
END $$;
DROP TRIGGER pf_challenge_cancel_guard ON public.swl_v56_challenges;
DROP FUNCTION public.swl_pf_challenge_cancel(uuid,uuid,text,bigint);
DROP FUNCTION swl_private.pf_challenge_cancel_guard();
-- Conservar tablas privadas, decisiones, RLS y permisos. Reinstalación requiere migración.
COMMIT;
