BEGIN;
SET LOCAL lock_timeout = '5s';
DROP FUNCTION public.swl_pf_archived_agenda_ids(uuid,uuid[]);
DROP FUNCTION public.swl_pf_backoffice_archive_act(uuid,integer,text,uuid);
DROP FUNCTION public.swl_pf_backoffice_archive_read(uuid);
CREATE OR REPLACE FUNCTION public.swl_pf_backoffice_capabilities()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE sponsors boolean := false; stadiums boolean := false;
BEGIN
 BEGIN PERFORM swl_private.pf_backoffice_require('sponsors'); sponsors:=true;
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN PERFORM swl_private.pf_backoffice_require('stadiums'); stadiums:=true;
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 RETURN jsonb_build_object('sponsors',sponsors,'stadiums',stadiums);
END $$;
DROP FUNCTION swl_private.pf_challenge_archive_require();
DROP INDEX swl_private.pf_backoffice_archive_audit_target;
DROP TABLE swl_private.pf_challenge_archive;
DROP TABLE swl_private.pf_challenge_archive_operator;
-- La bitácora PF-19 conserva todas las decisiones.
COMMIT;
