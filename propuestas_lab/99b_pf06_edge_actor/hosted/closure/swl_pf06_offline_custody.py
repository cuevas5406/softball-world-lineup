"""Offline custodian preparation and hosted verification for PF-06 LAB."""
import argparse
import base64
import hashlib
import hmac
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import tempfile

from swl_stage_document_edge_key import PROJECT, envelope, recover


def sha(data):
    return hashlib.sha256(data).hexdigest()


def openssl(args, data=None):
    return subprocess.run(
        ["openssl", *args], input=data, stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL, check=True,
    ).stdout


def restrict_write(path, data):
    with path.open("xb") as stream:
        os.fchmod(stream.fileno(), 0o600)
        stream.write(data)


def prepare(identity, directory):
    """Run only in the custodian's existing trusted environment."""
    directory.mkdir(mode=0o700, exist_ok=False)
    public = directory / "recipient.pem"
    restrict_write(public, openssl(["pkey", "-in", str(identity), "-pubout"]))
    key = secrets.token_hex(32).encode("ascii")
    backup = directory / "document-key.rsa-oaep"
    encrypted = envelope("encrypt", public, key)
    if len(encrypted) < 256:
        raise ValueError("RSA key below the custody minimum")
    restrict_write(backup, encrypted)
    if not hmac.compare_digest(recover(identity, backup), key):
        raise RuntimeError("Custodian recovery failed")
    receipt = json.dumps({
        "project": PROJECT, "key_sha256": sha(key), "backup_sha256": sha(encrypted),
        "recipient_sha256": sha(public.read_bytes()),
    }, sort_keys=True, separators=(",", ":")).encode()
    signature = openssl(["dgst", "-sha256", "-sign", str(identity)], receipt)
    restrict_write(directory / "receipt.json", json.dumps({
        "receipt": base64.b64encode(receipt).decode(),
        "signature": base64.b64encode(signature).decode(),
    }).encode())
    # Only for transfer directly into the protected environment secret.
    # Remove this temporary handoff copy once the custodian has transferred it.
    restrict_write(directory / "document-key.secret", key)


def verify(key, receipt_data, public, pinned_fingerprint):
    if not re.fullmatch(rb"[0-9a-f]{64}", key):
        raise ValueError("Invalid custody key")
    if not hmac.compare_digest(sha(public), pinned_fingerprint):
        raise ValueError("Unapproved custodian public key")
    receipt = base64.b64decode(receipt_data["receipt"], validate=True)
    signature = base64.b64decode(receipt_data["signature"], validate=True)
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder)
        restrict_write(path / "recipient.pem", public)
        restrict_write(path / "signature.bin", signature)
        openssl(["dgst", "-sha256", "-verify", str(path / "recipient.pem"),
                 "-signature", str(path / "signature.bin")], receipt)
    record = json.loads(receipt)
    if record["project"] != PROJECT or record["recipient_sha256"] != pinned_fingerprint:
        raise ValueError("Custodian receipt scope mismatch")
    if not hmac.compare_digest(record["key_sha256"], sha(key)):
        raise ValueError("Custodian receipt key mismatch")
    if not re.fullmatch(r"[0-9a-f]{64}", record["backup_sha256"]):
        raise ValueError("Invalid backup fingerprint")
    return record["backup_sha256"]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("custodian_identity", type=Path)
    parser.add_argument("private_output_directory", type=Path)
    args = parser.parse_args()
    try:
        prepare(args.custodian_identity, args.private_output_directory)
        print("PF06 LAB encrypted backup and signed recovery receipt prepared.")
    except Exception:
        raise SystemExit("PF06 offline custody failed. Sensitive diagnostics suppressed.") from None
