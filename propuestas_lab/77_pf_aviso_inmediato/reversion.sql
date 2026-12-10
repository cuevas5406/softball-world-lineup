BEGIN;
SET LOCAL lock_timeout = '5s';
DROP TRIGGER v59_notice_request_wake ON swl_private.v59_notice_inbox;
DROP FUNCTION swl_private.v59_notice_request_wake();
DROP FUNCTION public.swl_v59_notice_redeem_wake(uuid);
DROP TABLE swl_private.v59_notice_wake;
COMMIT;
