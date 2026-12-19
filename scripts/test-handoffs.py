"""Exercise the private queue from a checkout with isolated project settings."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "skills/handoff-triage/scripts/handoffs.py"


class HandoffTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name).resolve()
        self.repo = root / "repo"
        self.repo.mkdir()
        for args in (["init", "-q"], ["config", "codex-workflows.project", "example/work"],
                     ["-c", "user.name=test", "-c", "user.email=test@example.org",
                      "commit", "--allow-empty", "-qm", "initial"]):
            subprocess.run(["git", *args], cwd=self.repo, check=True)
        config = root / "config"
        self.env = dict(os.environ, XDG_CONFIG_HOME=str(config))
        settings = config / "codex-workflows/resources.json"
        settings.parent.mkdir(parents=True)
        settings.write_text(json.dumps({"knowledge_root": str(root / "private notes")}))
        self.folder = root / "private notes/projects/example/work"
        self.folder.mkdir(parents=True)
        self.note = self.folder / "idea-2026-04-02.md"
        self.note.write_text("first")
        self.log = self.folder / "HANDOFF-REVIEWS.md"

    def invoke(self, *args, refused=False):
        result = subprocess.run([sys.executable, str(SCRIPT), *args], cwd=self.repo,
                                env=self.env, capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, not refused, result)
        if not args and not refused:
            return json.loads(result.stdout)["queue"]

    def test_repeat_and_revision(self):
        for name in ("INDEX.md", "morning-handoffs-2026-04-01.md", "archive/note-2026-03-01.md"):
            path = self.folder / name
            path.parent.mkdir(exist_ok=True)
            path.write_text("ignore")
        copy = self.folder / "copy-2026-04-03.md"
        copy.write_text("first")
        item, = self.invoke()
        self.assertEqual(item["files"], [copy.name, self.note.name])
        self.assertFalse(self.log.exists())
        self.log.write_text("Earlier manual review")
        for state in ("pending", "parked", "done"):
            self.invoke("--record", item["review_token"], state, "review evidence")
            if state != "done":
                item, = self.invoke()
                self.assertEqual(item["state"], state)
        self.assertEqual(self.invoke(), [])
        self.assertEqual(len(self.log.read_text().splitlines()), 4)
        self.note.write_text("revised")
        (self.folder / "late-2025-01-01.md").write_text("late")
        self.assertEqual([r["files"] for r in self.invoke()],
                         [[self.note.name], ["late-2025-01-01.md"]])

    def test_earlier_finding_survives_parking(self):
        item, = self.invoke()
        # A decision written by the original helper stays visible without migration.
        self.log.write_text(f"- {item['sha256']} pending 2026-04-02 abc {self.note.name} — "
                            "Reuse reversed the result. Check transfer.\n")
        pending, = self.invoke()
        self.invoke("--record", pending["review_token"], "parked", "Wait for a fresh case.")
        parked, = self.invoke()
        self.assertEqual(parked["state"], "parked")
        first, second = parked["reviews"]
        self.assertIn("Reuse reversed the result", first["detail"])
        self.assertIn("Wait for a fresh case", second["detail"])

    def test_stale_reviews_cannot_replace_new_evidence_or_reopen_done(self):
        (self.folder / "other-2026-04-03.md").write_text("second")
        first, other = self.invoke()
        self.invoke("--record", first["review_token"], "pending", "First check")
        # Decisions for other notes from the same scan remain valid.
        self.invoke("--record", other["review_token"], "done", "Already covered")
        pending, = self.invoke()
        self.invoke("--record", pending["review_token"], "pending", "New evidence")
        for old in (first, pending):
            before = self.log.read_bytes()
            self.invoke("--record", old["review_token"], "done", "Old decision", refused=True)
            self.assertEqual(self.log.read_bytes(), before)
        current, = self.invoke()
        self.invoke("--record", current["review_token"], "done", "Resolved")
        before = self.log.read_bytes()
        self.invoke("--record", current["review_token"], "pending", "Late result", refused=True)
        self.assertEqual(self.log.read_bytes(), before)
        self.assertEqual(self.invoke(), [])

    def test_reject_stale_and_linked_inputs(self):
        token = self.invoke()[0]["review_token"]
        self.note.write_text("changed")
        self.invoke("--record", token, "done", "old evidence", refused=True)
        self.assertFalse(self.log.exists())
        self.log.symlink_to(self.note)
        self.invoke(refused=True)
        self.log.unlink()
        self.note.unlink()
        self.note.symlink_to(self.repo / ".git/HEAD")
        self.invoke(refused=True)
        self.note.unlink()
        self.folder.rmdir()
        self.invoke(refused=True)
        self.assertFalse(self.folder.exists())


if __name__ == "__main__":
    unittest.main()
