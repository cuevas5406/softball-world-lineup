BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION swl_private.v59_publish_batting_award(uuid,date,text,text,text,text,text);
DROP FUNCTION swl_private.v59_publish_award(uuid,date,text,text,text,text,text,text,integer,jsonb);
ALTER TABLE swl_private.v59_award_revisions DROP COLUMN publication_id, DROP COLUMN pending_count;
DROP TABLE swl_private.v59_award_publication_rules;
COMMIT;
