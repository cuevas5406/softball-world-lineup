#!/usr/bin/env python3
"""Read-only check of the LAB Supavisor session endpoint from a hosted runner."""
import hashlib
import os
from pathlib import Path
import re
import sys


class PreflightError(ValueError):
    """An allowlisted diagnostic with no connection data."""


def require_setting(name, missing):
    value = os.environ.get(name, "").strip()
    if not value:
        raise PreflightError(missing)
    return value


def connect_error(error):
    # Some libpq connection failures have no SQLSTATE. Match known markers
    # privately and return only fixed labels, never the driver message.
    state = getattr(error, "sqlstate", None)
    message = str(error).lower()
    if "tenant or user not found" in message or "tenant not found" in message:
        return "POOLER_TENANT_NOT_FOUND"
    if state == "28P01" or "password authentication failed" in message:
        return "AUTH_PASSWORD_REJECTED"
    if "no password supplied" in message:
        return "AUTH_PASSWORD_MISSING"
    if state == "28000" or "authentication" in message:
        return "AUTH_REJECTED"
    if "does not match host name" in message or "hostname mismatch" in message:
        return "TLS_HOSTNAME_MISMATCH"
    if "certificate verify failed" in message or "certificate has expired" in message:
        return "TLS_CERTIFICATE_CHAIN_FAILED"
    if "certificate" in message or "ssl" in message or "tls" in message:
        return "TLS_VERIFICATION_FAILED"
    if "could not translate host" in message or "name resolution" in message or "getaddrinfo" in message:
        return "DNS_RESOLUTION_FAILED"
    if "timeout" in message or "timed out" in message:
        return "NETWORK_TIMEOUT"
    if "network is unreachable" in message or "connection refused" in message or "no route to host" in message:
        return "NETWORK_CONNECTION_FAILED"
    return "CONNECT_FAILED_UNCLASSIFIED"

PROJECT = "wgeziptdoabyicufnrfk"
ROLE = "swl_pf99_edge"
CA_SHA256 = "700723581420dd1ac98fd7e9ac529f0ef210eadcaf87fc868a3ad7d114c2f3b7"
CA_FILE = Path(__file__).with_name("prod-ca-2021.crt")
POOLER = re.compile(r"aws-[0-9]+-us-east-1\.pooler\.supabase\.com")


def pooler_parameters(parameters, expected_host):
    if not POOLER.fullmatch(expected_host):
        raise PreflightError("POOLER_HOST_VARIABLE_INVALID")
    if parameters.get("host") != expected_host:
        raise PreflightError("DSN_HOST_MISMATCH")
    if parameters.get("user") != "postgres." + PROJECT or parameters.get("dbname") != "postgres":
        raise PreflightError("DSN_LAB_IDENTITY_MISMATCH")
    if parameters.get("port", "5432") != "5432":
        raise PreflightError("DSN_SESSION_PORT_REQUIRED")
    if not parameters.get("password"):
        raise PreflightError("DSN_PASSWORD_MISSING")
    if parameters["password"] in {"[YOUR-PASSWORD]", "[YOUR_DB_PASSWORD]", "YOUR-PASSWORD"}:
        raise PreflightError("DSN_PASSWORD_PLACEHOLDER")
    if set(parameters) - {"host", "port", "user", "dbname", "password", "sslmode"}:
        raise PreflightError("DSN_UNSUPPORTED_OPTION")
    return {
        **parameters,
        "port": "5432",
        "sslmode": "verify-full",
        "sslrootcert": str(CA_FILE.resolve()),
        "gssencmode": "disable",
        "connect_timeout": 10,
        "application_name": "swl-pf06-hosted-preflight",
    }


def check():
    import psycopg
    from psycopg.conninfo import conninfo_to_dict

    dsn = require_setting("SWL_LAB_POOLER_ADMIN_DSN", "DSN_SECRET_MISSING")
    host = require_setting("SWL_LAB_POOLER_HOST", "POOLER_HOST_VARIABLE_MISSING")
    try:
        parsed = conninfo_to_dict(dsn)
    except (psycopg.Error, ValueError, UnicodeError):
        raise PreflightError("DSN_PARSE_FAILED") from None
    params = pooler_parameters(parsed, host)
    try:
        digest = hashlib.sha256(CA_FILE.read_bytes()).hexdigest()
    except OSError:
        raise PreflightError("TLS_PROVIDER_CA_MISSING") from None
    if digest != CA_SHA256:
        raise PreflightError("TLS_PROVIDER_CA_HASH_MISMATCH")
    print("PF06 hosted preflight: configuration and pinned Supabase CA validated", flush=True)
    try:
        session = psycopg.connect(**params, autocommit=True)
    except psycopg.Error as exc:
        raise PreflightError(connect_error(exc)) from None
    with session as connection:
        if not connection.pgconn.ssl_in_use:
            raise PreflightError("TLS_NOT_ACTIVE")
        print("PF06 hosted preflight: authenticated TLS session established", flush=True)
        query = """
            SELECT current_user, current_database(), pg_backend_pid(),
                   rolcanlogin, rolinherit,
                   to_regprocedure('public.swl_pf99_edge_document(uuid,text,uuid,uuid,text,text)') IS NOT NULL
            FROM pg_roles WHERE rolname=%s
        """
        first = connection.execute(query, (ROLE,)).fetchone()
        second = connection.execute(query, (ROLE,)).fetchone()
        if first is None or first[:2] != ("postgres", "postgres") or first[3:] != (False, False, True):
            raise PreflightError("LAB_99B_STATE_MISMATCH")
        if first != second:
            raise PreflightError("POOLER_SESSION_BACKEND_CHANGED")
    print("PF06 hosted preflight: TLS verified, LAB 99B present, dedicated role NOLOGIN")


if __name__ == "__main__":
    try:
        check()
    except PreflightError as exc:
        sys.exit(f"PF06 hosted preflight failed [{exc}]. Sensitive diagnostics suppressed.")
    except Exception:
        sys.exit("PF06 hosted preflight failed [CLIENT_OR_QUERY_FAILED]. Sensitive diagnostics suppressed.")
