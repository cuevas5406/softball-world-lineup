BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_my_identity_document(text,text,text);
DROP FUNCTION public.swl_pf_team_document(uuid,uuid,text,text,text);
DROP FUNCTION public.swl_pf_revoke_document_consent(uuid);
DROP FUNCTION public.swl_pf_register_document_consent(uuid,uuid,uuid,text,text,timestamptz);
DROP FUNCTION swl_private.pf_purge_documents();
DROP FUNCTION swl_private.pf_set_document_hold(uuid,uuid,boolean);
DROP FUNCTION swl_private.pf_document_retention_lock();
-- Preserve all ciphertext, key material, consents, holds and audit history.
COMMIT;
