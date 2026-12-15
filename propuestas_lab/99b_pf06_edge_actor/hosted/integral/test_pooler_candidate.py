import os
import sys
import unittest
from unittest.mock import Mock, patch
from contextlib import nullcontext

import swl_provision_document_edge_pooler as runner


class PoolerCandidate(unittest.TestCase):
    def test_only_lab_session_parameters_and_proven_ca_are_used(self):
        host = "aws-0-us-east-1.pooler.supabase.com"
        with patch.dict(os.environ, {"SWL_LAB_POOLER_HOST": host}):
            params = {
                "host": host, "user": f"postgres.{runner.PROJECT}", "dbname": "postgres",
                "password": "synthetic", "port": "5432",
            }
            checked = runner.connection_parameters(params)
            self.assertEqual(checked["sslmode"], "verify-full")
            self.assertTrue(checked["sslrootcert"].endswith("prod-ca-2021.crt"))
            with self.assertRaises(ValueError):
                runner.connection_parameters({**params, "port": "6543"})

    def test_provision_routes_dedicated_role_via_same_pooler(self):
        connection = Mock()
        connection.pgconn.encrypt_password.return_value = b"SCRAM-SYNTHETIC"
        connection.execute.return_value.fetchone.return_value = ("expiry",)
        probe = Mock()
        connect = Mock(return_value=nullcontext(probe))
        api = Mock(side_effect=[set(), None, set(runner.SECRET_NAMES)])
        params = {"host": "aws-0-us-east-1.pooler.supabase.com"}
        psycopg = Mock()
        psycopg.sql.SQL.side_effect = lambda value: value
        with patch.dict(sys.modules, {"psycopg": psycopg}), patch.object(runner, "check_role"), patch.object(runner, "check_dedicated"):
            runner.provision(connection, connect, params, api, b"synthetic")
        self.assertEqual(connect.call_args.kwargs["user"], f"{runner.ROLE}.{runner.PROJECT}")
        dsn = api.call_args_list[1].args[1][0]["value"]
        self.assertIn("@" + params["host"] + ":5432/postgres", dsn)

    def test_client_tls_and_effective_database_identity(self):
        connection = Mock()
        connection.pgconn.ssl_in_use = False
        with self.assertRaisesRegex(RuntimeError, "TLS"):
            runner.assert_tls(connection, runner.ROLE)
        connection.execute.assert_not_called()
        connection.pgconn.ssl_in_use = True
        connection.execute.return_value.fetchone.return_value = ("postgres", "postgres")
        with self.assertRaisesRegex(RuntimeError, "identity"):
            runner.assert_tls(connection, runner.ROLE)


if __name__ == "__main__":
    unittest.main()
