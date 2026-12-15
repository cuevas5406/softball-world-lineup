from pathlib import Path
import hashlib
import json
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch

import swl_pf06_bootstrap_fixture as auth
from swl_pf06_offline_custody import prepare, verify


class Closure(unittest.TestCase):
    def test_offline_recovery_and_tampering(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)
            private = path / "private.pem"
            subprocess.run(["openssl", "genpkey", "-algorithm", "RSA", "-pkeyopt",
                            "rsa_keygen_bits:2048", "-out", str(private)],
                           check=True, capture_output=True)
            out = path / "sealed"
            prepare(private, out)
            key = (out / "document-key.secret").read_bytes()
            public = (out / "recipient.pem").read_bytes()
            receipt = json.loads((out / "receipt.json").read_bytes())
            fingerprint = hashlib.sha256(public).hexdigest()
            self.assertEqual(verify(key, receipt, public, fingerprint),
                             hashlib.sha256((out / "document-key.rsa-oaep").read_bytes()).hexdigest())
            with self.assertRaises(ValueError):
                verify(b"0" * 64, receipt, public, fingerprint)
            with self.assertRaises(ValueError):
                verify(key, receipt, public, "0" * 64)

    def test_auth_bootstrap_writes_only_fixed_identities_then_fixture(self):
        conn = Mock()
        conn.execute.return_value.fetchone.return_value = (True,)
        responses = [
            [{"api_key": "sb_publishable_fixture"}, {"name": "service_role", "api_key": "x.y.z"}],
            {"id": "00000000-0000-4000-8000-000000000001", "email": auth.NAMES["manager"]},
            {"id": "00000000-0000-4000-8000-000000000002", "email": auth.NAMES["outsider"]},
        ]
        with patch.object(auth, "assert_tls"), patch.object(auth, "request", side_effect=responses) as req:
            manifest = auth.bootstrap(conn, "fixture-token")
        self.assertEqual(manifest["manager"]["email"], auth.NAMES["manager"])
        self.assertNotEqual(manifest["manager"]["password"], manifest["outsider"]["password"])
        self.assertEqual([c.args[3]["email"] for c in req.call_args_list[1:]], list(auth.NAMES.values()))
        self.assertTrue(conn.execute.call_args.args[0].startswith("BEGIN;"))

    def test_nonpristine_fixture_sends_no_auth_requests(self):
        conn = Mock()
        conn.execute.return_value.fetchone.return_value = (False,)
        with patch.object(auth, "assert_tls"), patch.object(auth, "request") as req:
            with self.assertRaisesRegex(RuntimeError, "pristine"):
                auth.bootstrap(conn, "fixture-token")
        req.assert_not_called()


if __name__ == "__main__":
    unittest.main()
