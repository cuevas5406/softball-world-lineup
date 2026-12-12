#!/usr/bin/env python3
"""Provision an existing custodian key only through the direct, verified LAB endpoint."""
import argparse
from getpass import getpass
import re
import warnings

import psycopg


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
            if configured or not args.enable:
                print("Clave presente." if configured else "Clave pendiente.")
                return

            settings = dict(db.execute("""
                SELECT name, setting FROM pg_settings WHERE name IN
                  ('log_parameter_max_length','log_parameter_max_length_on_error','pgaudit.log_parameter')
            """).fetchall())
            if (settings.get("log_parameter_max_length") != "0" or
                settings.get("log_parameter_max_length_on_error") != "0" or
                settings.get("pgaudit.log_parameter", "off") != "off"):
                raise SystemExit("ABORTADO: revisar trazas de parámetros antes de habilitar.")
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
