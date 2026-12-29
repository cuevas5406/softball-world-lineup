BEGIN;
SET LOCAL lock_timeout='5s';
DO $guard$
DECLARE target regprocedure:=to_regprocedure('public.swl_v57_batted_ball(uuid,bigint,text,uuid,jsonb)');
  body text; definition text; old_acl aclitem[]; old_owner oid; old_conf text[];
BEGIN
 SELECT prosrc,proacl,proowner,proconfig INTO body,old_acl,old_owner,old_conf FROM pg_proc WHERE oid=target;
 IF md5(body) IS DISTINCT FROM '86e9921f80b7b718cbe17a3daecf3605' THEN
   RAISE EXCEPTION 'SWL_HIT_OUT_DEPENDENCY_CHANGED'; END IF;
 definition:=pg_get_functiondef(target);
 EXECUTE replace(definition,'d NOT IN (0,-4)','d NOT IN (0,3,-4)');
 IF NOT EXISTS(SELECT FROM pg_proc WHERE oid=target AND md5(prosrc)='cbf1321a26d5a81418eb635a1878d0ed'
   AND proacl IS NOT DISTINCT FROM old_acl AND proowner=old_owner
   AND proconfig IS NOT DISTINCT FROM old_conf AND prosecdef) THEN
   RAISE EXCEPTION 'SWL_HIT_OUT_CONTRACT_CHANGED'; END IF;
END $guard$;
COMMIT;
