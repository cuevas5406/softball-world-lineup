BEGIN;
SET LOCAL lock_timeout = '5s';
-- Revert only the pilot access; retain all prior sports records and award revisions.
DROP FUNCTION swl_private.v59_award_pilot_provisional(uuid,date,text,text,integer,jsonb);
DROP FUNCTION swl_private.v59_award_pilot_page(date,text,timestamptz,uuid);
REVOKE USAGE ON SCHEMA swl_private FROM swl_awards_pilot;
DROP ROLE swl_awards_pilot;
COMMIT;
