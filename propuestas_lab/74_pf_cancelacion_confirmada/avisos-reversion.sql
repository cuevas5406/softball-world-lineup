BEGIN;
DROP TRIGGER pf_challenge_cancel_notice ON swl_private.pf_challenge_cancel_audit;
DROP FUNCTION swl_private.pf_challenge_cancel_notice();
COMMIT;
