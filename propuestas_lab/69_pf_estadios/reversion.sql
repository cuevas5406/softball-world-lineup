BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_stadium_submit(uuid,text,text,text,text,text,numeric,numeric);
DROP FUNCTION public.swl_pf_stadiums(uuid,text);
-- Conservar el directorio privado para una eventual recuperación.
COMMIT;
