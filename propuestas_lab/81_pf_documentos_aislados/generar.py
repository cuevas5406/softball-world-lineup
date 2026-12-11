"""Derive the candidate from the existing 68 and 70 client contracts."""
from pathlib import Path

root = Path(__file__).resolve().parent


def body(folder):
    sql = (root.parent / folder / "instalacion.sql").read_text()
    assert sql.startswith("BEGIN;\nSET LOCAL lock_timeout='5s';\n")
    assert sql.endswith("COMMIT;\n")
    return sql.split("\n", 2)[2].removesuffix("COMMIT;\n")


identity = body("68_pf_documentos")
team = body("70_pf_consentimiento_documentos")
identity = identity.replace(
    "updated_at timestamptz NOT NULL DEFAULT now()",
    """updated_at timestamptz NOT NULL DEFAULT now(),
  retention_id uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),
  withdrawn_at timestamptz"""
)
identity = identity.replace(
    "DELETE FROM swl_private.pf_identity_document d WHERE d.player_id=player;",
    """UPDATE swl_private.pf_identity_document d SET withdrawn_at=clock_timestamp()
      WHERE d.player_id=player AND d.withdrawn_at IS NULL;"""
).replace("      SELECT decrypted_secret INTO STRICT secret_key\n      FROM vault.decrypted_secrets WHERE name='swl_pf_document_key';",
          "      SELECT material INTO STRICT secret_key FROM swl_private.pf_document_key;")
identity = identity.replace("encrypted_number=EXCLUDED.encrypted_number,updated_at=now();",
    """encrypted_number=EXCLUDED.encrypted_number,updated_at=now()
      WHERE swl_private.pf_identity_document.withdrawn_at IS NULL
        AND NOT EXISTS (SELECT FROM swl_private.pf_document_hold h
          WHERE h.retention_id=swl_private.pf_identity_document.retention_id);
      IF NOT FOUND THEN RAISE EXCEPTION 'PF_DOCUMENT_RETENTION_PENDING' USING ERRCODE='55000'; END IF;""")
identity = identity.replace("WHERE d.player_id=player),", "WHERE d.player_id=player AND d.withdrawn_at IS NULL),")
team = team.replace("encrypted_number bytea NOT NULL,", """encrypted_number bytea NOT NULL,
  retention_id uuid NOT NULL UNIQUE DEFAULT gen_random_uuid(),""")
team = team.replace("  SELECT decrypted_secret INTO STRICT secret_key FROM vault.decrypted_secrets\n    WHERE name='swl_pf_document_key';",
    """  SELECT material INTO secret_key FROM swl_private.pf_document_key;
  IF secret_key IS NULL THEN RAISE EXCEPTION 'PF_DOCUMENT_STORAGE_UNAVAILABLE'; END IF;""")
# Keep the original record from being overwritten after its capture grant ends.
team = team.replace("kind=EXCLUDED.kind,encrypted_number=EXCLUDED.encrypted_number;",
    """kind=EXCLUDED.kind,encrypted_number=EXCLUDED.encrypted_number
    WHERE EXISTS (SELECT FROM swl_private.pf_document_consent c
      WHERE c.id=swl_private.pf_team_document.consent_id AND c.revoked_at IS NULL
        AND c.expires_at>clock_timestamp() FOR SHARE)
      AND NOT EXISTS (SELECT FROM swl_private.pf_document_hold h
        WHERE h.retention_id=swl_private.pf_team_document.retention_id);
    IF NOT FOUND THEN RAISE EXCEPTION 'PF_DOCUMENT_RETENTION_PENDING' USING ERRCODE='55000'; END IF;""")
identity = identity.replace("    WHEN 'save' THEN", """    WHEN 'save' THEN
      PERFORM swl_private.pf_document_retention_lock();""")
team = team.replace("  SELECT id INTO approval", """  IF p_action='capture' THEN PERFORM swl_private.pf_document_retention_lock(); END IF;
  SELECT id INTO approval""")
assert "vault." not in identity + team
sql = """BEGIN;
SET LOCAL lock_timeout='5s';
DO $$ BEGIN
  IF current_user <> 'postgres' OR EXISTS (
    SELECT FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role')
      AND (rolsuper OR pg_has_role(rolname,'postgres','SET') OR pg_has_role(rolname,'postgres','USAGE'))
  ) THEN RAISE EXCEPTION 'PF_DOCUMENT_KEY_ISOLATION'; END IF;
END $$;
-- La clave solo se aprovisiona por separado, desde una sesión del custodio.
CREATE UNLOGGED TABLE swl_private.pf_document_key (
  singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
  material text NOT NULL CHECK(material ~ '^[a-f0-9]{64}$')
);
ALTER TABLE swl_private.pf_document_key ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON swl_private.pf_document_key FROM PUBLIC,anon,authenticated,service_role;

""" + identity + team + (root / "retencion.sql").read_text() + "COMMIT;\n"
(root / "instalacion.sql").write_text(sql)
