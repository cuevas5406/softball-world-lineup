BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION swl_private.v59_award_batting_credits(date,text,text,text);
COMMIT;
