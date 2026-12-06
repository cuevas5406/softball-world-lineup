BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_publication(text,uuid,uuid,boolean,boolean,text);
-- Conservar autorizaciones, retiros y auditoría para respetar las decisiones ya registradas.
COMMIT;
