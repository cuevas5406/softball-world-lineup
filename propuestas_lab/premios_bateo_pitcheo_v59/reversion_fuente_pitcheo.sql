BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION swl_private.v59_award_pitching_page(date,text,timestamptz,uuid);
COMMIT;
