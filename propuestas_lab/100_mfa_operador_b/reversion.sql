BEGIN;
SET LOCAL lock_timeout = '5s';

DO $$
BEGIN
  IF current_user <> 'postgres'
     OR (SELECT md5(prosrc) FROM pg_catalog.pg_proc
         WHERE oid = 'public.swl_pf_backoffice_totp_enrollment_allowed()'::regprocedure)
        IS DISTINCT FROM '5c976e066f0b9718d1b4a1762e36c60d'
     OR NOT EXISTS (
       SELECT FROM pg_catalog.pg_trigger
       WHERE tgname='swl_pf_mfa_b_consume' AND tgrelid='auth.mfa_factors'::regclass
         AND tgfoid='swl_private.pf_mfa_b_consume()'::regprocedure
     )
     OR (SELECT count(*) FROM pg_catalog.pg_depend
         WHERE refclassid='pg_catalog.pg_proc'::regclass
           AND refobjid='swl_private.pf_mfa_b_consume()'::regprocedure) <> 1
  THEN RAISE EXCEPTION 'SWL_MFA_B_ROLLBACK_CONTRACT'; END IF;
END
$$;

CREATE OR REPLACE FUNCTION public.swl_pf_backoffice_totp_enrollment_allowed()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
 SELECT auth.uid() IS NOT NULL AND coalesce(auth.jwt()->>'aal','')='aal1'
 AND EXISTS (SELECT FROM auth.sessions s WHERE s.user_id=auth.uid()
   AND s.id::text=auth.jwt()->>'session_id' AND (s.not_after IS NULL OR s.not_after>now()))
 AND (EXISTS(SELECT FROM swl_private.v59_ad_admin a WHERE a.user_id=auth.uid())
      OR EXISTS(SELECT FROM swl_private.pf_stadium_reviewer a WHERE a.account_id=auth.uid()));
$$;

-- The sole dependent object was verified above. postgres owns this function.
DROP FUNCTION swl_private.pf_mfa_b_consume() CASCADE;
DROP TABLE swl_private.pf_mfa_b_enrollment;
COMMIT;
