-- Reversión candidata, no ejecutar en LAB sin autorización.
BEGIN;
DROP FUNCTION public.swl_pf_backoffice_capabilities();
DROP FUNCTION public.swl_pf_backoffice_sponsors(uuid,integer,jsonb);
DROP FUNCTION public.swl_pf_backoffice_stadiums();
DROP FUNCTION public.swl_pf_backoffice_stadium_decision(uuid,boolean);
DROP FUNCTION public.swl_pf_backoffice_stadium_picture(uuid);
DROP FUNCTION swl_private.pf_backoffice_require(text);
-- Se conserva la auditoría y los datos administrativos.
COMMIT;
