from pathlib import Path
import unittest

UI = (Path(__file__).resolve().parents[1] / "lib/main.dart").read_text()

class AgendaActionContracts(unittest.TestCase):
    def test_external_approval_action(self):
        block = UI[UI.index("Future<void> _externalInvite("):UI.index("Future<void> _requestExternalMatch(")]
        self.assertIn("Navigator.pop(dialog, 'approve'), child: const Text('Aprobar rival')", block)

    def test_joint_cancellation_accept_action(self):
        block = UI[UI.index("Future<void> _jointChallengeCancellation("):UI.index("Widget _challengeCard(")]
        self.assertIn("Navigator.pop(dialog, 'accept')", block)
        self.assertNotIn("Navigator.pop(dialog, 'approve')", block)
        self.assertIn("'accept' => 'ACCEPTED'", block)
        self.assertIn("'p_revision': revision", block)
