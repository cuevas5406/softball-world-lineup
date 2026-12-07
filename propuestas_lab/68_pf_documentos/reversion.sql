BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_my_identity_document(text,text,text);
-- Los documentos cifrados se conservan en la tabla privada.
COMMIT;
