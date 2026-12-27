BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION public.swl_v59_award_standings(date,text,text,text,text);
DROP TABLE swl_private.v59_award_positions;
DROP TABLE swl_private.v59_award_revisions;
DROP FUNCTION swl_private.v59_award_freeze_positions();
DROP FUNCTION swl_private.v59_award_freeze_revision();
COMMIT;
