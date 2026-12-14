BEGIN;
SET LOCAL lock_timeout = '5s';

LOCK TABLE auth.mfa_factors IN SHARE ROW EXCLUSIVE MODE;

DO $$
BEGIN
  IF current_user <> 'postgres'
     OR (SELECT md5(prosrc) FROM pg_catalog.pg_proc
         WHERE oid = 'public.swl_pf_backoffice_totp_enrollment_allowed()'::regprocedure)
        IS DISTINCT FROM '2ac36d9440739b56bc4d1485e448bd94'
     OR NOT has_table_privilege(current_user, 'auth.mfa_factors', 'TRIGGER')
     OR NOT EXISTS (
       SELECT FROM auth.users WHERE id = '555553de-0a0d-43bb-a9d5-41b89bae035f'
         AND deleted_at IS NULL AND (banned_until IS NULL OR banned_until <= now())
     )
     OR EXISTS (
       SELECT FROM auth.mfa_factors WHERE user_id = '555553de-0a0d-43bb-a9d5-41b89bae035f'
         AND factor_type = 'totp'
     )
  THEN RAISE EXCEPTION 'SWL_MFA_B_PRECONDITION'; END IF;
END
$$;

CREATE TABLE swl_private.pf_mfa_b_enrollment (
  account_id uuid PRIMARY KEY CHECK (account_id = '555553de-0a0d-43bb-a9d5-41b89bae035f'),
  expires_at timestamptz NOT NULL,
  consumed_at timestamptz
);
ALTER TABLE swl_private.pf_mfa_b_enrollment ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_mfa_b_enrollment FROM PUBLIC, anon, authenticated, service_role, authenticator;
INSERT INTO swl_private.pf_mfa_b_enrollment (account_id, expires_at)
VALUES ('555553de-0a0d-43bb-a9d5-41b89bae035f', statement_timestamp() + interval '24 hours');

CREATE FUNCTION swl_private.pf_mfa_b_consume() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  UPDATE swl_private.pf_mfa_b_enrollment
  SET consumed_at = statement_timestamp()
  WHERE account_id = NEW.user_id AND consumed_at IS NULL;
  RETURN NULL;
END
$$;
REVOKE ALL ON FUNCTION swl_private.pf_mfa_b_consume() FROM PUBLIC, anon, authenticated, service_role, authenticator;

CREATE TRIGGER swl_pf_mfa_b_consume
AFTER INSERT OR UPDATE OF status ON auth.mfa_factors
FOR EACH ROW WHEN (
  NEW.user_id = '555553de-0a0d-43bb-a9d5-41b89bae035f'
  AND NEW.factor_type = 'totp' AND NEW.status = 'verified'
)
EXECUTE FUNCTION swl_private.pf_mfa_b_consume();

CREATE OR REPLACE FUNCTION public.swl_pf_backoffice_totp_enrollment_allowed()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
 SELECT auth.uid() IS NOT NULL AND coalesce(auth.jwt()->>'aal','')='aal1'
 AND EXISTS (SELECT FROM auth.sessions s WHERE s.user_id=auth.uid()
   AND s.id::text=auth.jwt()->>'session_id' AND (s.not_after IS NULL OR s.not_after>now()))
 AND (EXISTS(SELECT FROM swl_private.v59_ad_admin a WHERE a.user_id=auth.uid())
      OR EXISTS(SELECT FROM swl_private.pf_stadium_reviewer a WHERE a.account_id=auth.uid())
      OR EXISTS (
        SELECT FROM swl_private.pf_mfa_b_enrollment e
        WHERE e.account_id=auth.uid() AND e.consumed_at IS NULL
          AND e.expires_at>statement_timestamp()
          AND NOT EXISTS (
            SELECT FROM auth.mfa_factors f
            WHERE f.user_id=e.account_id AND f.factor_type='totp'
              AND f.status='verified'
          )
      ));
$$;

DO $$
BEGIN
  IF NOT has_function_privilege('authenticated', 'public.swl_pf_backoffice_totp_enrollment_allowed()', 'EXECUTE')
     OR EXISTS (
       SELECT FROM pg_roles r WHERE r.rolname IN ('anon','service_role','authenticator')
         AND has_function_privilege(r.oid, 'public.swl_pf_backoffice_totp_enrollment_allowed()', 'EXECUTE')
     )
  THEN RAISE EXCEPTION 'SWL_MFA_B_ACL'; END IF;
END
$$;
COMMIT;
