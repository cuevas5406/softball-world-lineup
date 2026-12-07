BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_team_document(uuid,uuid,text,text,text);
DROP FUNCTION public.swl_pf_revoke_document_consent(uuid);
DROP FUNCTION public.swl_pf_register_document_consent(uuid,uuid,uuid,text,text,timestamptz);
-- Conservar documentos, autorizaciones y auditoría privados.
COMMIT;
