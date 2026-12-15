"""External backup and recovery primitives for the hosted PF-06 candidate."""
import hashlib
import hmac
import re
import secrets

ALGORITHM = "RSAES_OAEP_SHA_256"
PREFIX = "swl/pf06-lab/"


def stage_and_verify(kms, storage, *, key_arn, bucket, run_id, attempt):
    """Return the key in memory and a receipt. The RSA private key remains in KMS."""
    if not re.fullmatch(r"[0-9]+", run_id) or not re.fullmatch(r"[0-9]+", attempt):
        raise ValueError("Invalid workflow identifiers")
    if not re.fullmatch(r"arn:aws:kms:[a-z0-9-]+:[0-9]{12}:key/[a-f0-9-]{36}", key_arn):
        raise ValueError("Dedicated KMS key ARN required")
    object_key = f"{PREFIX}{run_id}/{attempt}/document-key.rsa-oaep"
    documentary_key = secrets.token_hex(32).encode("ascii")
    ciphertext = kms.encrypt(
        KeyId=key_arn, EncryptionAlgorithm=ALGORITHM, Plaintext=documentary_key
    )["CiphertextBlob"]
    if len(ciphertext) not in (256, 384, 512):
        raise ValueError("Unexpected RSA envelope length")
    storage.put_object(
        Bucket=bucket, Key=object_key, Body=ciphertext, IfNoneMatch="*",
        ContentType="application/octet-stream",
    )
    with storage.get_object(Bucket=bucket, Key=object_key)["Body"] as body:
        restored = body.read(513)
    if restored != ciphertext:
        raise RuntimeError("External backup round-trip failed")
    recovered = kms.decrypt(
        KeyId=key_arn, EncryptionAlgorithm=ALGORITHM, CiphertextBlob=restored
    )["Plaintext"]
    if not hmac.compare_digest(documentary_key, recovered):
        raise RuntimeError("Documentary key recovery failed")
    return documentary_key, {"object": object_key, "sha256": hashlib.sha256(restored).hexdigest()}
