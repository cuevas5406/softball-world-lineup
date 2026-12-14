#!/usr/bin/env python3
"""Stage or recover the PF99 key on a trusted operator runner without printing it."""
import argparse
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import urllib.request

PROJECT = "wgeziptdoabyicufnrfk"
NAME = "SWL_DOCUMENT_EDGE_KEY"
ENDPOINT = f"https://api.supabase.com/v1/projects/{PROJECT}/secrets"


def envelope(mode, key_file, data):
    options = ["openssl", "pkeyutl", "-" + mode, "-inkey", str(key_file),
               "-pkeyopt", "rsa_padding_mode:oaep", "-pkeyopt", "rsa_oaep_md:sha256",
               "-pkeyopt", "rsa_mgf1_md:sha256"]
    if mode == "encrypt":
        options.append("-pubin")
    return subprocess.run(options, input=data, capture_output=True, check=True).stdout


def stage(public_key, bundle):
    key = secrets.token_hex(32).encode()
    encrypted = envelope("encrypt", public_key, key)
    if len(encrypted) < 256:
        raise ValueError("RSA key too small")
    with bundle.open("xb") as artifact:
        artifact.write(encrypted)
        artifact.flush()
        os.fsync(artifact.fileno())


def recover(private_key, bundle):
    key = envelope("decrypt", private_key, bundle.read_bytes())
    if not re.fullmatch(rb"[0-9a-f]{64}", key):
        raise ValueError("Wrong backup key")
    return key


def upload(key):
    token = os.environ["SWL_LAB_MANAGEMENT_TOKEN"]
    headers = {"Authorization": "Bearer " + token, "Content-Type": "application/json"}
    with urllib.request.urlopen(urllib.request.Request(ENDPOINT, headers=headers), timeout=20) as response:
        if any(item["name"] == NAME for item in json.load(response)):
            raise ValueError("Existing key must not be overwritten")
    body = json.dumps([{"name": NAME, "value": key.decode()}]).encode()
    with urllib.request.urlopen(urllib.request.Request(ENDPOINT, data=body, headers=headers,
                                                       method="POST"), timeout=20) as response:
        if not 200 <= response.status < 300:
            raise ValueError("Upload not confirmed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("stage", "verify", "install"))
    parser.add_argument("recipient", type=Path)
    parser.add_argument("encrypted_backup", type=Path)
    args = parser.parse_args()
    try:
        if args.mode == "stage":
            stage(args.recipient,args.encrypted_backup)
            print("Respaldo cifrado preparado. Verifica la recuperación con el custodio.")
        else:
            key = recover(args.recipient,args.encrypted_backup)
            if args.mode == "install":
                upload(key)
                print("Provisión confirmada en LAB.")
            else:
                print("Se pudo recuperar la clave del respaldo.")
    except Exception:
        raise SystemExit("Operación no confirmada. Verifica el estado sin mostrar credenciales.") from None


if __name__ == "__main__":
    main()
