import io
import unittest
from unittest.mock import Mock

from swl_check_pf06_hosted_pooler import CA_FILE, PROJECT, connect_error, pooler_parameters
from swl_pf06_managed_custody import stage_and_verify


class HostedPreparation(unittest.TestCase):
    host = "aws-0-us-east-1.pooler.supabase.com"
    key = "arn:aws:kms:us-east-1:000000000000:key/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"

    def test_pooler_uses_session_port_and_verified_tls(self):
        params = dict(host=self.host, user=f"postgres.{PROJECT}", dbname="postgres", password="fixture")
        options = pooler_parameters(params, self.host)
        self.assertEqual(options["sslmode"], "verify-full")
        self.assertEqual(options["sslrootcert"], str(CA_FILE.resolve()))
        for change in (
            {"port": "6543"}, {"user": "postgres.another"}, {"host": "example.invalid"},
            {"hostaddr": "127.0.0.1"},
        ):
            with self.subTest(change=change), self.assertRaises(ValueError):
                pooler_parameters({**params, **change}, self.host)

    def test_connection_errors_emit_only_fixed_diagnostics(self):
        fixture = "postgresql://postgres:fake-secret@fixture.invalid/postgres"
        for detail, code in (
            ("Tenant or user not found", "POOLER_TENANT_NOT_FOUND"),
            ("password authentication failed", "AUTH_PASSWORD_REJECTED"),
            ("SSL certificate verify failed", "TLS_CERTIFICATE_CHAIN_FAILED"),
            ("server certificate does not match host name", "TLS_HOSTNAME_MISMATCH"),
            ("could not translate host name", "DNS_RESOLUTION_FAILED"),
            ("connection timed out", "NETWORK_TIMEOUT"),
            ("unexpected pg error", "CONNECT_FAILED_UNCLASSIFIED"),
        ):
            with self.subTest(code=code):
                self.assertEqual(connect_error(RuntimeError(f"{detail} {fixture}")), code)

    def test_custody_writes_only_ciphertext_and_requires_readback(self):
        kms, storage = Mock(), Mock()
        encrypted = b"x" * 256
        kms.encrypt.return_value = {"CiphertextBlob": encrypted}
        kms.decrypt.side_effect = lambda **kwargs: {"Plaintext": kms.encrypt.call_args.kwargs["Plaintext"]}
        storage.get_object.return_value = {"Body": io.BytesIO(encrypted)}
        key, receipt = stage_and_verify(
            kms, storage, key_arn=self.key, bucket="fixture", run_id="123", attempt="1"
        )
        self.assertEqual(len(key), 64)
        self.assertNotIn(key, storage.put_object.call_args.kwargs["Body"])
        self.assertEqual(storage.put_object.call_args.kwargs["IfNoneMatch"], "*")
        self.assertEqual(receipt["object"], "swl/pf06-lab/123/1/document-key.rsa-oaep")
        self.assertEqual(len(receipt["sha256"]), 64)

    def test_corrupt_external_copy_stops_before_recovery(self):
        kms, storage = Mock(), Mock()
        kms.encrypt.return_value = {"CiphertextBlob": b"x" * 256}
        storage.get_object.return_value = {"Body": io.BytesIO(b"wrong")}
        with self.assertRaisesRegex(RuntimeError, "round-trip"):
            stage_and_verify(kms, storage, key_arn=self.key, bucket="fixture", run_id="123", attempt="2")
        kms.decrypt.assert_not_called()


if __name__ == "__main__":
    unittest.main()
