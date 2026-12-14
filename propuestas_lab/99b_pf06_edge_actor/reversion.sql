BEGIN;
SET LOCAL lock_timeout='5s';
SELECT swl_private.pf_document_retention_lock();
LOCK TABLE swl_private.pf_document_key,swl_private.pf_identity_document,swl_private.pf_team_document
  IN SHARE ROW EXCLUSIVE MODE;
DO $$ BEGIN
  IF current_user <> 'postgres'
     OR EXISTS(SELECT FROM swl_private.pf_document_key)
     OR EXISTS(SELECT FROM swl_private.pf_identity_document)
     OR EXISTS(SELECT FROM swl_private.pf_team_document)
  THEN RAISE EXCEPTION 'PF99_STORAGE_NOT_EMPTY'; END IF;
END $$;

DROP FUNCTION public.swl_pf99_edge_document(uuid,text,uuid,uuid,text,text);
REVOKE USAGE ON SCHEMA public FROM swl_pf99_edge;
DROP ROLE swl_pf99_edge;
DROP FUNCTION swl_private.pf99b_team_document(uuid,uuid,uuid,text,text,text);
DROP FUNCTION swl_private.pf99b_identity_document(uuid,text,text,text);
DROP FUNCTION swl_private.pf99b_can_manage_roster(uuid,uuid);
GRANT EXECUTE ON FUNCTION public.swl_pf_my_identity_document(text,text,text),
  public.swl_pf_team_document(uuid,uuid,text,text,text) TO authenticated;
COMMIT;
