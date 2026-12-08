BEGIN;
DROP FUNCTION public.swl_pf_external_lineup(uuid,uuid,uuid,jsonb);
DROP FUNCTION public.swl_pf_external_challenge(text,uuid,uuid,text);
-- Los retos, rivales incorporados y códigos se conservan.
COMMIT;
