-- Reversión candidata, no ejecutar en LAB sin autorización.
BEGIN;
DROP FUNCTION public.swl_pf_backoffice_capabilities();
DROP FUNCTION public.swl_pf_backoffice_sponsors(uuid,integer,jsonb);
DROP FUNCTION public.swl_pf_backoffice_stadiums();
DROP FUNCTION public.swl_pf_backoffice_stadium_decision(uuid,boolean);
DROP FUNCTION public.swl_pf_backoffice_stadium_picture(uuid);
CREATE OR REPLACE FUNCTION public.swl_pf_stadium_picture(p_stadium uuid DEFAULT NULL,p_game uuid DEFAULT NULL)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $picture$
 SELECT encode(p.png,'base64') FROM swl_private.pf_stadium_picture p
 JOIN swl_private.pf_stadium s ON s.id=p.stadium_id
 WHERE auth.uid() IS NOT NULL AND (
   (p_game IS NULL AND p_stadium=s.id AND (s.approved OR EXISTS(
       SELECT FROM swl_private.pf_stadium_reviewer WHERE account_id=auth.uid())))
   OR (p_stadium IS NULL AND p_game IS NOT NULL AND s.approved AND EXISTS(
       SELECT FROM swl_private.pf_challenge_stadium c
       JOIN public.swl_v56_challenges h ON h.id=c.challenge_id
       WHERE c.stadium_id=s.id AND h.game_id=p_game
         AND public.swl_pf_game_stadium(p_game) IS NOT NULL)))
 LIMIT 1
$picture$;
DROP FUNCTION swl_private.pf_backoffice_require(text);
-- Restaurar únicamente los permisos registrados antes del corte.
DO $restore$
DECLARE entry record;
BEGIN
 FOR entry IN SELECT signature,role_name,grantable FROM swl_private.pf_backoffice_legacy_acl LOOP
   IF entry.signature NOT IN ('public.swl_v59_manage_sponsor(uuid,integer,jsonb)',
       'public.swl_pf_stadium_review_queue()','public.swl_pf_stadium_review_decision(uuid,boolean)')
      OR entry.role_name NOT IN ('PUBLIC','anon','authenticated','service_role')
   THEN RAISE EXCEPTION 'PF_BACKOFFICE_ACL_INVALID'; END IF;
   EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO %s%s',entry.signature,
     CASE WHEN entry.role_name='PUBLIC' THEN 'PUBLIC' ELSE quote_ident(entry.role_name) END,
     CASE WHEN entry.grantable THEN ' WITH GRANT OPTION' ELSE '' END);
 END LOOP;
END
$restore$;
DROP TABLE swl_private.pf_backoffice_legacy_acl;
-- Se conserva la auditoría y los datos administrativos.
COMMIT;
