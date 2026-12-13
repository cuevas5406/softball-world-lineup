BEGIN;
SET LOCAL lock_timeout = '5s';

DO $$
BEGIN
  IF to_regclass('swl_private.pf_backoffice_audit') IS NULL
     OR to_regprocedure('swl_private.pf_challenge_archive_require()') IS NULL
     OR to_regprocedure('public.swl_pf_editorial(text,text,uuid,integer,jsonb)') IS NULL THEN
    RAISE EXCEPTION 'PF94_PREREQUISITES';
  END IF;
END $$;

CREATE FUNCTION public.swl_pf_backoffice_my_audit()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  capabilities jsonb := public.swl_pf_backoffice_capabilities();
  sponsors boolean := (capabilities->'sponsors') IS NOT DISTINCT FROM 'true'::jsonb;
  stadiums boolean := (capabilities->'stadiums') IS NOT DISTINCT FROM 'true'::jsonb;
  archive boolean := (capabilities->'archive') IS NOT DISTINCT FROM 'true'::jsonb;
BEGIN
  IF NOT (sponsors OR stadiums OR archive) THEN
    RAISE EXCEPTION 'PF_BACKOFFICE_ACCESS' USING ERRCODE = '42501';
  END IF;
  RETURN (
    SELECT coalesce(jsonb_agg(jsonb_build_object('action', a.action,
      'target_id', a.target_id, 'recorded_at', a.recorded_at) ORDER BY a.id DESC), '[]'::jsonb)
    FROM (
      SELECT id, action, target_id, recorded_at
      FROM swl_private.pf_backoffice_audit
      WHERE account_id = auth.uid()
        AND (
          sponsors AND action IN ('sponsor_create', 'sponsor_update', 'editorial_publish')
          OR stadiums AND action IN ('stadium_approve', 'stadium_private')
          OR archive AND action IN ('challenge_archive_request', 'challenge_archive_approve', 'challenge_archive_restore')
        )
      ORDER BY id DESC
      LIMIT 50
    ) a
  );
END $$;

REVOKE ALL ON FUNCTION public.swl_pf_backoffice_my_audit() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swl_pf_backoffice_my_audit() TO authenticated;
COMMIT;
