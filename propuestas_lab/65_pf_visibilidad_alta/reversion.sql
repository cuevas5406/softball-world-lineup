BEGIN;
SET LOCAL lock_timeout='5s';
DROP FUNCTION public.swl_pf_register_public_player(
  uuid,uuid,text,text,text,text,text,text,boolean,boolean,text);
COMMIT;
