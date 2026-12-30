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
        attempt = self.step("claim a")["attempt"]
        self.step("pause")
        pending = self.step()
        self.assertTrue(pending["paused"])
        self.assertEqual(pending["claimed"], "a")
        self.assertIsNone(pending["turn"])
        # The send preceded the pause. Confirmation arrived later.
        self.step(f"sent a t1 {attempt}")
        self.assertIsNone(self.step("finish t1")["next"])
        self.step("claim b", refused=True)
        self.assertEqual(self.step("resume")["next"], "b")

    def test_cancel_unsent_claim_while_paused(self):
        self.step("init a b")
        attempt = self.step("claim a")["attempt"]
        self.step("pause")
        # The coordinator established that no send took place.
        self.assertIsNone(self.step(f"cancel a {attempt}")["next"])
        self.step("claim a", refused=True)
        self.assertEqual(self.step("resume")["next"], "a")

    def test_retry_distinguishes_attempts_even_when_visit_repeats(self):
        self.step("init a")
        first = self.step("claim a")
        self.assertTrue(first["attempt"])
        self.step(f"sent a t1 {first['attempt']}")
        self.assertIsNone(self.step("finish t1 incomplete")["attempt"])
        self.step(f"claim a {first['attempt']}", refused=True)
        retry = self.step("claim a")
        self.assertEqual(first["visit"], retry["visit"])
        self.assertNotEqual(first["attempt"], retry["attempt"])
        self.step("pause")
        for command in ("cancel a", "sent a late"):
            self.step(command, refused=True)
            self.step(f"{command} {first['attempt']}", refused=True)
        self.assertEqual(self.step()["attempt"], retry["attempt"])
        self.step(f"sent a t2 {retry['attempt']}")
        self.assertEqual(self.step("finish t2")["completed"], 1)

    def test_legacy_claim_can_be_reconciled_before_upgrading(self):
        history = "init a\nclaim a\nsent a t1\nfinish t1 incomplete\nclaim a\n"
        for resolution in ("cancel a", "sent a t2"):
            with self.subTest(resolution=resolution):
                self.log.write_text(history)
                self.assertIsNone(self.step()["attempt"])
                self.step(resolution)
                if resolution.startswith("sent"):
                    self.step("finish t2")
                new = self.step("claim a")["attempt"]
                self.assertTrue(new)
                self.assertTrue(self.log.read_text().startswith(history))
                self.assertIsNone(self.step(f"cancel a {new}")["attempt"])

    def test_partial_round(self):
        self.step("init fix timing other")
        self.step("park other")
        self.step("claim timing", refused=True)
        attempt = self.step("claim fix")["attempt"]
        self.assertEqual(self.step()["claimed"], "fix")
        self.step("claim fix", refused=True)
        self.step(f"sent fix turn1 {attempt}")
        self.assertIsNone(self.step()["next"])  # A wait timed out.
        self.step(f"cancel fix {attempt}", refused=True)
        self.step("finish owner-turn", refused=True)
        self.step("pause")
        self.assertIsNone(self.step("finish turn1")["next"])
        self.step("claim timing", refused=True)
        self.assertEqual(self.step("resume")["next"], "timing")
        attempt = self.step("claim timing")["attempt"]
        self.step(f"sent timing turn1 {attempt}", refused=True)
        self.step(f"sent timing turn2 {attempt}")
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
            self.step(f"sent a t{i} {slot['attempt']}")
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
        attempt = self.step("claim a")["attempt"]
        self.step(f"cancel a {attempt}")
        self.step("park a")
        attempt = self.step("claim b")["attempt"]
        self.step(f"sent b t {attempt}")
        self.step("finish t")
        self.assertEqual(self.step("ready a")["next"], "c")
        with self.log.open("a") as log:
            log.write("claim c")
        self.step("claim c", refused=True)


if __name__ == "__main__":
    unittest.main()
