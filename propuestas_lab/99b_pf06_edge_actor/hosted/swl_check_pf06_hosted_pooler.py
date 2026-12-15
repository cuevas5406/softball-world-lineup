#!/usr/bin/env python3
"""Read-only check of the LAB Supavisor session endpoint from a hosted runner."""
import os
import re
import sys

PROJECT = "wgeziptdoabyicufnrfk"
ROLE = "swl_pf99_edge"
POOLER = re.compile(r"aws-[0-9]+-us-east-1\.pooler\.supabase\.com")


def pooler_parameters(parameters, expected_host):
    if not POOLER.fullmatch(expected_host) or parameters.get("host") != expected_host:
        raise ValueError("Unexpected LAB pooler host")
    if parameters.get("user") != "postgres." + PROJECT or parameters.get("dbname") != "postgres":
        raise ValueError("Unexpected LAB connection identity")
    if parameters.get("port", "5432") != "5432" or not parameters.get("password"):
        raise ValueError("Session mode and custodied password required")
    if set(parameters) - {"host", "port", "user", "dbname", "password", "sslmode"}:
        raise ValueError("Unexpected connection parameter")
    return {
        **parameters,
        "port": "5432",
        "sslmode": "verify-full",
        "sslrootcert": "system",
        "gssencmode": "disable",
        "connect_timeout": 10,
        "application_name": "swl-pf06-hosted-preflight",
    }


def check():
    import psycopg
    from psycopg.conninfo import conninfo_to_dict

    params = pooler_parameters(
        conninfo_to_dict(os.environ["SWL_LAB_POOLER_ADMIN_DSN"]),
        os.environ["SWL_LAB_POOLER_HOST"],
    )
    with psycopg.connect(**params, autocommit=True) as connection:
        if not connection.pgconn.ssl_in_use:
            raise RuntimeError("Client TLS missing")
        query = """
            SELECT current_user, current_database(), pg_backend_pid(),
                   rolcanlogin, rolinherit,
                   to_regprocedure('public.swl_pf99_edge_document(uuid,text,uuid,uuid,text,text)') IS NOT NULL
            FROM pg_roles WHERE rolname=%s
        """
        first = connection.execute(query, (ROLE,)).fetchone()
        second = connection.execute(query, (ROLE,)).fetchone()
        if first is None or first[:2] != ("postgres", "postgres") or first[3:] != (False, False, True):
            raise RuntimeError("Unexpected LAB 99B state")
        if first != second:
            raise RuntimeError("Backend changed in session mode")
    print("PF06 hosted preflight: TLS verified, LAB 99B present, dedicated role NOLOGIN")


if __name__ == "__main__":
    try:
        check()
    except Exception:
        sys.exit("PF06 hosted preflight failed. Sensitive diagnostics suppressed.")
