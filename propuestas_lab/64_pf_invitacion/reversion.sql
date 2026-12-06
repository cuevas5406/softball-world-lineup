BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_link_request(text,text,uuid,uuid,uuid);
-- Elimina solicitudes no consumidas. Conserva vínculos y la auditoría oficial.
DROP TABLE swl_private.pf_link_request;
COMMIT;
