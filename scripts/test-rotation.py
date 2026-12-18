"""Rehearse serial dispatch without contacting live chats."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "skills/round-robin/scripts/rotation.py"


class RotationTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.log = Path(directory.name) / "private run"

    def step(self, command="", refused=False):
        previous = self.log.read_bytes() if self.log.exists() else None
        result = subprocess.run([sys.executable, str(SCRIPT), str(self.log), *command.split()],
                                capture_output=True, text=True)
        if refused:
            self.assertEqual(result.returncode, 2, result)
            self.assertEqual(self.log.read_bytes() if self.log.exists() else None, previous)
        else:
            self.assertEqual(result.returncode, 0, result.stderr)
            return json.loads(result.stdout)

    def test_pause_before_send_confirmation(self):
        self.step("init a b")
        self.step("claim a")
        self.step("pause")
        pending = self.step()
        self.assertTrue(pending["paused"])
        self.assertEqual(pending["claimed"], "a")
        self.assertIsNone(pending["turn"])
        # The send preceded the pause. Confirmation arrived later.
        self.step("sent a t1")
        self.assertIsNone(self.step("finish t1")["next"])
        self.step("claim b", refused=True)
        self.assertEqual(self.step("resume")["next"], "b")

    def test_cancel_unsent_claim_while_paused(self):
        self.step("init a b")
        self.step("claim a")
        self.step("pause")
        # The coordinator established that no send took place.
        self.assertIsNone(self.step("cancel a")["next"])
        self.step("claim a", refused=True)
        self.assertEqual(self.step("resume")["next"], "a")

    def test_partial_round(self):
        self.step("init fix timing other")
        self.step("park other")
        self.step("claim timing", refused=True)
        self.step("claim fix")
        self.assertEqual(self.step()["claimed"], "fix")
        self.step("claim fix", refused=True)
        self.step("sent fix turn1")
        self.assertIsNone(self.step()["next"])  # A wait timed out.
        self.step("cancel fix", refused=True)
        self.step("finish owner-turn", refused=True)
        self.step("pause")
        self.assertIsNone(self.step("finish turn1")["next"])
        self.step("claim timing", refused=True)
        self.assertEqual(self.step("resume")["next"], "timing")
        self.step("claim timing")
        self.step("sent timing turn1", refused=True)
        self.step("sent timing turn2")
        self.assertEqual(self.step("finish turn2 incomplete park")["completed"], 1)
        self.assertIsNone(self.step("park fix")["next"])
        self.assertEqual(self.step("ready timing")["visit"], 1)

    def test_reminders_are_per_worker(self):
        self.step("init a b")
        self.step("park b")
        for i in range(1, 6):
            slot = self.step("claim a")
            self.assertEqual(slot["check_due"], i == 3)
            self.assertEqual(slot["consider_review"], i == 5)
            self.step(f"sent a t{i}")
            flag = {3: "check", 5: "review"}.get(i, "")
            after = self.step(f"finish t{i} {flag}")
        self.assertFalse(after["consider_review"])
        self.assertTrue(after["check_due"])
        self.assertEqual(self.step("ready b")["visit"], 1)
        self.assertFalse(self.step()["check_due"])
        self.assertTrue(self.step("--every 1 4")["check_due"])

    def test_reconcile_claim_and_reject_corruption(self):
        self.step("init a a", refused=True)
        self.step("init a b c")
        self.step("init a b", refused=True)
        self.step("claim a")
        self.step("cancel a")
        self.step("park a")
        self.step("claim b")
        self.step("sent b t")
        self.step("finish t")
        self.assertEqual(self.step("ready a")["next"], "c")
        with self.log.open("a") as log:
            log.write("claim c")
        self.step("claim c", refused=True)


if __name__ == "__main__":
    unittest.main()
