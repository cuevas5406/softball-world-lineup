#!/usr/bin/env python3
"""Provision or revoke the PF-06 synthetic pilot. No deployment is performed."""
import argparse
import json
import os
import secrets
import urllib.request
from pathlib import Path

from swl_stage_document_edge_key import ENDPOINT, NAME, PROJECT, recover

ROLE = "swl_pf99_edge"
HOST = f"db.{PROJECT}.supabase.co"
DB_SECRET = "SWL_DOCUMENT_EDGE_DB_URL"
SECRET_NAMES = (DB_SECRET, NAME)
LOCK_ID = 590099


class RejectRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def secret_api(token, method="GET", payload=None):
    body = json.dumps(payload).encode() if payload is not None else None
    request = urllib.request.Request(
        ENDPOINT, data=body, method=method,
        headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"},
    )
    with urllib.request.build_opener(RejectRedirect()).open(request, timeout=20) as response:
        if method == "GET":
            return {item["name"] for item in json.load(response)}
    return None


def validate_admin_parameters(parameters):
    if (parameters.get("host"), parameters.get("user"), parameters.get("dbname")) != (
        HOST, "postgres", "postgres"
    ):
        raise ValueError("LAB direct connection required")
    if parameters.get("port", "5432") != "5432":
        raise ValueError("Unexpected port")
    if set(parameters) - {"host", "user", "dbname", "port", "password", "sslmode", "sslrootcert"}:
        raise ValueError("Unexpected connection parameters")


def assert_tls(connection, expected_role):
    result = connection.execute(
        "SELECT current_user, current_database(), "
        "coalesce((SELECT ssl FROM pg_stat_ssl WHERE pid=pg_backend_pid()),false)"
    ).fetchone()
    if result != (expected_role, "postgres", True):
        raise RuntimeError("Database identity or TLS mismatch")


def connection_parameters(parameters):
    # Never pass a hostaddr, service definition, or options to libpq.
    return {
        **parameters, "sslmode": "verify-full", "gssencmode": "disable",
        "port": "5432", "connect_timeout": 10, "application_name": "swl-pf06-lab-pilot",
    }


def check_role(connection):
    role = connection.execute(
        """
        SELECT rolcanlogin, rolinherit, rolsuper, rolcreaterole, rolcreatedb,
               rolreplication, rolbypassrls,
               EXISTS(SELECT FROM pg_auth_members WHERE member=pg_roles.oid)
        FROM pg_roles WHERE rolname=%s
        """, (ROLE,)
    ).fetchone()
    if role != (False,) * 8:
        raise RuntimeError("Unexpected dedicated role")
    if connection.execute(
        "SELECT to_regprocedure('public.swl_pf99_edge_document(uuid,text,uuid,uuid,text,text)') "
        "IS NOT NULL"
    ).fetchone() != (True,):
        raise RuntimeError("SQL 99B missing")


def check_dedicated(connection):
    assert_tls(connection, ROLE)
    if connection.execute(
        """
        SELECT has_function_privilege(
          current_user,'public.swl_pf99_edge_document(uuid,text,uuid,uuid,text,text)','EXECUTE'
        ), EXISTS (
          SELECT FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
          WHERE n.nspname IN ('public','swl_private') AND c.relkind IN ('r','p','v','m','f')
            AND has_schema_privilege(current_user,n.oid,'USAGE')
            AND has_table_privilege(current_user,c.oid,'SELECT,INSERT,UPDATE,DELETE')
        )
        """
    ).fetchone() != (True, False):
        raise RuntimeError("Dedicated role privileges mismatch")


def revoke_role(connection):
    connection.execute("ALTER ROLE swl_pf99_edge NOLOGIN PASSWORD NULL")
    remaining = connection.execute(
        "SELECT coalesce(bool_and(pg_terminate_backend(pid, 5000)),true) "
        "FROM pg_stat_activity WHERE usename=%s AND pid<>pg_backend_pid()", (ROLE,)
    ).fetchone()
    if remaining != (True,):
        raise RuntimeError("Dedicated sessions require cleanup")


def cleanup(connection, api):
    errors = False
    try:
        revoke_role(connection)
    except Exception:
        errors = True
    try:
        api("DELETE", list(SECRET_NAMES))
        if set(SECRET_NAMES) & api():
            errors = True
    except Exception:
        errors = True
    return not errors


def provision(connection, connect, params, api, key):
    check_role(connection)
    if set(SECRET_NAMES) & api():
        raise RuntimeError("Pilot secret names already occupied")
    password = secrets.token_urlsafe(48)
    verifier = connection.pgconn.encrypt_password(
        password.encode("ascii"), ROLE.encode("ascii"), b"scram-sha-256"
    ).decode("ascii")
    expires = connection.execute(
        "SELECT (clock_timestamp() + interval '24 hours')::text"
    ).fetchone()[0]
    try:
        from psycopg import sql
        connection.execute(
            sql.SQL("ALTER ROLE swl_pf99_edge LOGIN PASSWORD {} VALID UNTIL {}").format(
                sql.Literal(verifier), sql.Literal(expires)
            )
        )
        dedicated = {
            **params, "user": ROLE, "password": password,
        }
        with connect(**dedicated, autocommit=True) as probe:
            check_dedicated(probe)
        url = f"postgresql://{ROLE}:{password}@{HOST}:5432/postgres"
        api("POST", [{"name": DB_SECRET, "value": url}, {"name": NAME, "value": key.decode("ascii")}])
        if not set(SECRET_NAMES) <= api():
            raise RuntimeError("Secret installation not confirmed")
    except BaseException:
        if not cleanup(connection, api):
            raise RuntimeError("Manual pilot cleanup required") from None
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("provision", "cleanup"))
    parser.add_argument("--project", required=True, choices=(PROJECT,))
    parser.add_argument("--recipient", type=Path, help="Custodian private RSA key")
    parser.add_argument("--backup", type=Path, help="Encrypted documentary key backup")
    args = parser.parse_args()
    if args.action == "provision" and (args.recipient is None or args.backup is None):
        parser.error("provision requires --recipient and --backup")
    try:
        import psycopg
        from psycopg.conninfo import conninfo_to_dict
        parameters = conninfo_to_dict(os.environ["SWL_LAB_ADMIN_DSN"])
        validate_admin_parameters(parameters)
        if not parameters.get("password"):
            raise ValueError("Custodied admin credential required")
        parameters = connection_parameters(parameters)
        token = os.environ["SWL_LAB_MANAGEMENT_TOKEN"]

        def api(method="GET", payload=None):
            return secret_api(token, method, payload)

        with psycopg.connect(**parameters, autocommit=True) as connection:
            assert_tls(connection, "postgres")
            if connection.execute("SELECT pg_try_advisory_lock(%s)", (LOCK_ID,)).fetchone() != (True,):
                raise RuntimeError("Pilot mutex busy")
            if args.action == "cleanup":
                if not cleanup(connection, api):
                    raise RuntimeError("Manual pilot cleanup required")
            else:
                provision(connection, psycopg.connect, parameters, api, recover(args.recipient, args.backup))
        print(f"PF06 LAB {args.action} confirmed")
    except BaseException:
        raise SystemExit(
            "PF06 LAB operation failed. Verify LOGIN, sessions and both secret names before retrying."
        ) from None


if __name__ == "__main__":
    main()
