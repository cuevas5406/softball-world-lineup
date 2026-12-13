BEGIN;
SET LOCAL lock_timeout='5s';
DO $patch$
DECLARE definition text := pg_get_functiondef('public.swl_pf_backoffice_my_audit()'::regprocedure);
  original text := $old$  RETURN (
    SELECT coalesce(jsonb_agg(
      jsonb_build_object('action', a.action, 'target_id', a.target_id, 'recorded_at', a.recorded_at)
        || CASE WHEN a.destination_id IS NULL THEN '{}'::jsonb
                ELSE jsonb_build_object('destination_id',a.destination_id) END
      ORDER BY a.recorded_at DESC,a.id DESC NULLS LAST,a.target_id), '[]'::jsonb)
    FROM (
      SELECT id, action, target_id, recorded_at, NULL::uuid AS destination_id
      FROM swl_private.pf_backoffice_audit
      WHERE account_id = auth.uid()
        AND (
          sponsors AND action IN ('sponsor_create', 'sponsor_update', 'editorial_publish')
          OR stadiums AND action IN ('stadium_approve', 'stadium_private', 'stadium_edit')
          OR archive AND action IN ('challenge_archive_request', 'challenge_archive_approve', 'challenge_archive_restore')
        )
      UNION ALL
      SELECT NULL::bigint, 'stadium_merge', source_id, merged_at, target_id
      FROM swl_private.pf91_stadium_merge
      WHERE stadiums AND actor_id = auth.uid()
      ORDER BY recorded_at DESC,id DESC NULLS LAST,target_id
      LIMIT 50
    ) a
  );
$old$;
  replacement text := $new$  RETURN (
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
$new$;
BEGIN
  IF to_regprocedure('public.swl_pf_backoffice_stadium_edit(uuid,text,jsonb)') IS NULL
     OR to_regclass('swl_private.pf91_stadium_merge') IS NULL
     OR cardinality(string_to_array(definition,original)) IS DISTINCT FROM 2
  THEN RAISE EXCEPTION 'PF96_CONTRATO_DIFERENTE'; END IF;
  EXECUTE replace(definition,original,replacement);
END $patch$;
COMMIT;
