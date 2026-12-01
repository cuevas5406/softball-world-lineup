"""Contratos estáticos; NO sustituyen ejecutar SQL en PostgreSQL."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1] / "propuestas_lab"
FILES = {
    "agenda": ROOT / "51_agenda_v58/SWL-Agenda-Confirmada-borrador.sql",
    "stats": ROOT / "52_ficha_v58/SWL-Ficha-Deportiva-borrador.sql",
    "runner": ROOT / "52_ficha_v58/SWL-Corredores-Ficha-borrador.sql",
}
BUNDLE = ROOT / "52_ficha_v58/SWL-Agenda-Fichas-ensayo-conjunto.sql"


class V58SqlContracts(unittest.TestCase):
    def test_drafts_remain_rollback_only(self):
        for name, path in FILES.items():
            with self.subTest(name=name):
                sql = path.read_text()
                self.assertRegex(sql, r"(?m)^BEGIN;\s*$")
                self.assertRegex(sql, r"(?m)^ROLLBACK;\s*$")
                self.assertNotRegex(sql, r"(?m)^COMMIT;\s*$")

    def test_bundle_has_single_rollback(self):
        sql = BUNDLE.read_text()
        self.assertEqual(len(re.findall(r"(?m)^BEGIN;\s*$", sql)), 1)
        self.assertEqual(len(re.findall(r"(?m)^ROLLBACK;\s*$", sql)), 1)
        self.assertNotRegex(sql, r"(?m)^COMMIT;\s*$")
        for name, path in FILES.items():
            with self.subTest(name=name):
                function_name = re.search(
                    r"CREATE FUNCTION\s+(public\.\w+)", path.read_text()
                ).group(1)
                self.assertIn("CREATE FUNCTION " + function_name, sql)

    def test_security_requirements(self):
        for name, path in FILES.items():
            with self.subTest(name=name):
                sql = path.read_text()
                self.assertIn("SECURITY DEFINER", sql)
                self.assertIn("SET search_path = ''", sql)
                self.assertRegex(sql, r"REVOKE ALL ON FUNCTION .* FROM PUBLIC, anon")
                self.assertRegex(sql, r"GRANT EXECUTE ON FUNCTION .* TO authenticated")
                self.assertIn("auth.uid()", sql)

    def test_runner_does_not_expose_private_fields(self):
        sql = FILES["runner"].read_text()
        for field in ("phone_number", "photo_path", "account_id", "verified_email"):
            self.assertNotIn(field, sql)
        for predicate in ("g.version=p_version", "r.game_version=p_version",
                          "g.status='IN_PROGRESS'", "p_base IN (1,2,3)"):
            self.assertIn(predicate, sql)

    def test_stats_official_only_and_cursor_guarded(self):
        sql = FILES["stats"].read_text()
        self.assertIn("g.status='OFFICIAL'", sql)
        self.assertIn("STATS_CURSOR_INVALID", sql)
        self.assertIn("STATS_PERIOD_INVALID", sql)
        self.assertIn("LIMIT 6", sql)

    def test_schedule_requires_accepted_not_canceled(self):
        sql = FILES["agenda"].read_text()
        self.assertIn("c.status = 'ACCEPTED'", sql)
        self.assertIn("g.status = 'SCHEDULED'", sql)


if __name__ == "__main__":
    unittest.main()
