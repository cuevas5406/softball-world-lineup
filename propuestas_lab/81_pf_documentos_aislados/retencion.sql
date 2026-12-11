-- This section is incorporated in instalacion.sql. Do not apply separately.
CREATE TABLE swl_private.pf_document_hold (
  retention_id uuid NOT NULL,
  case_reference uuid NOT NULL,
  PRIMARY KEY(retention_id,case_reference)
);
CREATE TABLE swl_private.pf_document_retention_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  retention_id uuid NOT NULL,
  action text NOT NULL CHECK(action IN ('hold','release','purge')),
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE swl_private.pf_document_hold ENABLE ROW LEVEL SECURITY;
ALTER TABLE swl_private.pf_document_retention_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_document_hold,swl_private.pf_document_retention_audit
  FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swl_private.pf_document_retention_lock()
RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
  IF current_setting('transaction_isolation') <> 'read committed' THEN
    RAISE EXCEPTION 'PF_DOCUMENT_RETENTION_ISOLATION' USING ERRCODE='25001';
  END IF;
  PERFORM pg_advisory_xact_lock(81906, 81907);
END $$;

CREATE FUNCTION swl_private.pf_set_document_hold(
  p_retention_id uuid, p_case_reference uuid, p_active boolean
) RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
  -- Serialize hold placement and release against the purge transaction.
  PERFORM swl_private.pf_document_retention_lock();
  IF p_active IS NULL OR p_case_reference IS NULL OR p_retention_id IS NULL THEN
    RAISE EXCEPTION 'PF_DOCUMENT_HOLD_INVALID' USING ERRCODE='22023';
  END IF;
  IF p_active THEN
    IF NOT EXISTS (SELECT FROM swl_private.pf_identity_document WHERE retention_id=p_retention_id)
       AND NOT EXISTS (SELECT FROM swl_private.pf_team_document WHERE retention_id=p_retention_id) THEN
      RAISE EXCEPTION 'PF_DOCUMENT_HOLD_UNKNOWN' USING ERRCODE='22023';
    END IF;
    INSERT INTO swl_private.pf_document_hold VALUES(p_retention_id,p_case_reference)
      ON CONFLICT DO NOTHING;
  ELSE
    DELETE FROM swl_private.pf_document_hold h
      WHERE h.retention_id=p_retention_id AND h.case_reference=p_case_reference;
  END IF;
  IF FOUND THEN
    INSERT INTO swl_private.pf_document_retention_audit(retention_id,action)
      VALUES(p_retention_id,CASE WHEN p_active THEN 'hold' ELSE 'release' END);
  END IF;
END $$;

CREATE FUNCTION swl_private.pf_purge_documents()
RETURNS bigint LANGUAGE plpgsql SET search_path='' AS $$
DECLARE removed bigint;
BEGIN
  PERFORM swl_private.pf_document_retention_lock();
  WITH identity_purge AS (
    DELETE FROM swl_private.pf_identity_document d
    WHERE d.withdrawn_at <= statement_timestamp()-interval '720 hours'
      AND NOT EXISTS (SELECT FROM swl_private.pf_document_hold h WHERE h.retention_id=d.retention_id)
    RETURNING d.retention_id
  ), roster_purge AS (
    DELETE FROM swl_private.pf_team_document d USING swl_private.pf_document_consent c
    WHERE c.id=d.consent_id
      AND least(c.revoked_at,c.expires_at) <= statement_timestamp()-interval '720 hours'
      AND NOT EXISTS (SELECT FROM swl_private.pf_document_hold h WHERE h.retention_id=d.retention_id)
    RETURNING d.retention_id
  )
  INSERT INTO swl_private.pf_document_retention_audit(retention_id,action)
    SELECT retention_id,'purge' FROM identity_purge
    UNION ALL SELECT retention_id,'purge' FROM roster_purge;
  GET DIAGNOSTICS removed = ROW_COUNT;
  RETURN removed;
END $$;
REVOKE ALL ON FUNCTION swl_private.pf_document_retention_lock(), swl_private.pf_set_document_hold(uuid,uuid,boolean),
  swl_private.pf_purge_documents() FROM PUBLIC,anon,authenticated,service_role;
