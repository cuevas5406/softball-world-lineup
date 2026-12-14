"""Exercise provisioning and rollback without network access or credentials."""
import sys
import unittest
from contextlib import nullcontext
from types import SimpleNamespace
from unittest.mock import Mock, patch

import swl_provision_document_edge_lab as pilot


class ProvisionTest(unittest.TestCase):
    def setUp(self):
        self.connection = Mock()
        self.connection.pgconn.encrypt_password.return_value = b"SCRAM-SYNTHETIC"
        self.connection.execute.return_value.fetchone.return_value = ("synthetic-expiry",)
        self.api = Mock()
        self.probe = Mock()
        self.connect = Mock(return_value=nullcontext(self.probe))
        self.psycopg = SimpleNamespace(sql=SimpleNamespace(SQL=lambda value: value, Literal=repr))

    def run_provision(self):
        with patch.dict(sys.modules, {"psycopg": self.psycopg}), \
             patch.object(pilot, "check_role"), patch.object(pilot, "check_dedicated"):
            pilot.provision(self.connection, self.connect, {}, self.api, b"synthetic-key")

    def test_provision(self):
        self.api.side_effect = [set(), None, set(pilot.SECRET_NAMES)]
        self.run_provision()
        statement = self.connection.execute.call_args.args[0]
        self.assertIn("SCRAM-SYNTHETIC", statement)
        generated = self.connect.call_args.kwargs["password"]
        self.assertNotIn(generated, statement)
        self.assertEqual(self.api.call_args_list[1].args[0], "POST")

    def test_existing_names_abort_before_login(self):
        self.api.return_value = {pilot.DB_SECRET}
        with self.assertRaisesRegex(RuntimeError, "occupied"):
            self.run_provision()
        self.connection.execute.assert_not_called()

    def test_uncertain_upload_revokes_and_cleans(self):
        self.api.side_effect = [set(), OSError("fixture"), None, set()]
        with patch.object(pilot, "revoke_role") as revoke:
            with self.assertRaises(OSError):
                self.run_provision()
            revoke.assert_called_once_with(self.connection)
        self.assertEqual(self.api.call_args_list[2].args, ("DELETE", list(pilot.SECRET_NAMES)))

    def test_reject_wrong_lab_destination(self):
        with self.assertRaises(ValueError):
            pilot.validate_admin_parameters(
                {"host": "example.invalid", "user": "postgres", "dbname": "postgres"}
            )


if __name__ == "__main__":
    unittest.main()
