import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
VERIFY = ROOT / 'scripts' / 'swl_verify_lab_signature.sh'


class LabSigningTest(unittest.TestCase):
    def verify(self, actual, expected, *, status=0):
        with tempfile.TemporaryDirectory() as folder:
            tool = Path(folder) / 'apksigner'
            tool.write_text('#!/bin/bash\nprintf "%s\\n" "$REPORT"\nexit "$STATUS"\n')
            tool.chmod(0o700)
            return subprocess.run(
                ['bash', str(VERIFY), 'test.apk', expected, str(tool)],
                env={**os.environ, 'REPORT': actual, 'STATUS': str(status)},
                capture_output=True, text=True,
            )

    def test_compares_the_pinned_sha256_across_report_formats(self):
        digest = 'ab' * 32
        report = f'V2 Signer: certificate SHA-256 digest: {digest}\n'
        report += f'Signer #1 certificate SHA-256 digest: {digest.upper()}'
        result = self.verify(report, ':'.join(['AB'] * 32))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), digest)

    def test_rejects_missing_wrong_or_additional_signers(self):
        prefix = 'Signer #1 certificate SHA-256 digest: '
        pinned = 'ab' * 32
        for report in ('', prefix + 'cd' * 32, prefix + pinned + '\n' + prefix + 'cd' * 32):
            with self.subTest(report=report):
                self.assertNotEqual(self.verify(report, pinned).returncode, 0)

    def test_rejects_invalid_pin_and_apk_verification_failure(self):
        report = 'Signer #1 certificate SHA-256 digest: ' + 'ab' * 32
        self.assertNotEqual(self.verify(report, '').returncode, 0)
        self.assertNotEqual(self.verify(report, 'ab' * 32, status=1).returncode, 0)
