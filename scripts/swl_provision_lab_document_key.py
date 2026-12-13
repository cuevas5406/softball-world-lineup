#!/usr/bin/env python3
"""Provision an existing custodian key only through the direct, verified LAB endpoint."""
import argparse
from getpass import getpass
import re
import warnings

import psycopg


# The SQL is fixed. The custodian key is supplied as a server-side bind parameter.
LOG_SETTINGS = {
    "log_parameter_max_length": ("0", "SET LOCAL log_parameter_max_length = 0"),
    "log_parameter_max_length_on_error": ("0", "SET LOCAL log_parameter_max_length_on_error = 0"),
    "pgaudit.log_parameter": ("off", "SET LOCAL pgaudit.log_parameter = off"),
    # A failing CHECK or trigger can put a row value in an error's DETAIL.
    "log_error_verbosity": ("terse", "SET LOCAL log_error_verbosity = terse"),
}


def read_log_settings(db):
    return {name: (setting, can_set) for name, setting, can_set in db.execute("""
        SELECT name, setting, has_parameter_privilege(current_user, name, 'SET')
          FROM pg_settings
         WHERE name = ANY(%s)
    """, (list(LOG_SETTINGS),)).fetchall()}


def logging_issues(settings):
    return {name: settings.get(name, ("no disponible", False))
            for name, (expected, _) in LOG_SETTINGS.items()
            if (name != "pgaudit.log_parameter" or name in settings)
            and settings.get(name, (None, False))[0] != expected}


def protect_transaction(db, settings):
    issues = logging_issues(settings)
    blocked = [name for name, (_, can_set) in issues.items() if not can_set]
    if blocked:
        raise SystemExit("ABORTADO: falta permiso SET para " + ", ".join(blocked) + ".")
    for name in issues:
        db.execute(LOG_SETTINGS[name][1])
    remaining = logging_issues(read_log_settings(db))
    if remaining:
        raise SystemExit("ABORTADO: protección de trazas sin confirmar: " + ", ".join(remaining) + ".")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--enable", action="store_true",
                        help="Install the backed-up key after explicit authorization")
    args = parser.parse_args()

    with warnings.catch_warnings():
        warnings.simplefilter("error")
        password = getpass("Contraseña PostgreSQL para LAB: ")
        with psycopg.connect(host="db.wgeziptdoabyicufnrfk.supabase.co", port=5432,
                             dbname="postgres", user="postgres", password=password,
                             sslmode="verify-full", connect_timeout=5) as db:
            configured, unsafe_roles = db.execute("""
                SELECT EXISTS (SELECT FROM swl_private.pf_document_key),
                  EXISTS (SELECT FROM pg_roles r
                    WHERE rolname IN ('anon','authenticated','service_role')
                      AND has_table_privilege(r.oid,'swl_private.pf_document_key',
                        'SELECT,INSERT,UPDATE,DELETE,TRUNCATE'))
            """).fetchone()
            if unsafe_roles:
                raise SystemExit("ABORTADO: roles de aplicación con acceso a la clave.")
            settings = read_log_settings(db)
            for name, (effective, can_set) in settings.items():
                print(f"{name}={effective} · SET permitido: {'sí' if can_set else 'no'}")
            if "pgaudit.log_parameter" not in settings:
                print("pgaudit.log_parameter: no registrado en esta sesión.")
            if configured or not args.enable:
                print("Clave presente." if configured else "Clave pendiente.")
                issues = logging_issues(settings)
                if issues:
                    print("Ajustes que requieren protección durante la provisión: " + ", ".join(issues))
                return

            protect_transaction(db, settings)
            db.execute("SET LOCAL lock_timeout = '5s'")
            db.execute("LOCK TABLE swl_private.pf_document_key IN SHARE ROW EXCLUSIVE MODE")
            if db.execute("SELECT EXISTS (SELECT FROM swl_private.pf_document_key)").fetchone()[0]:
                raise SystemExit("ABORTADO: la clave ya fue provisionada en otra sesión.")
            key = getpass("Clave respaldada por el custodio (64 hex): ")
            if not re.fullmatch(r"[a-f0-9]{64}", key):
                raise SystemExit("ABORTADO: formato de clave inválido.")
            db.execute("INSERT INTO swl_private.pf_document_key(material) VALUES (%s)", (key,))
            db.commit()
            print("Clave provisionada. Verifica recuperación con un documento sintético.")


if __name__ == "__main__":
    try:
        main()
    except (psycopg.Error, Warning):
        raise SystemExit("ABORTADO: no se confirmó la operación. Consulta el estado antes de repetir.") from None
