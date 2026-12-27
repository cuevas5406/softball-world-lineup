BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION swl_private.v59_award_batting_scores(date,text,text,text);
COMMIT;
