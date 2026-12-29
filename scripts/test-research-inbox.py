"""Exercise the installed layout from outside Git, using two isolated laptop copies."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "skills/research-inbox/scripts/inbox.py"
# Change only OS identification. Each process uses its own real XDG settings and filesystem.
RUN = """
import platform, runpy, sys
platform.system = lambda name=sys.argv[1]: name
platform.release = lambda: "6.6-microsoft-standard-WSL2"
sys.argv = sys.argv[2:]
runpy.run_path(sys.argv[0], run_name="__main__")
"""
MAC, WSL = "Darwin", "Linux"
PACKET = "example/repo/Intel check/README.md"
RETURN = "example/repo/measurements/READY.md"


class ResearchInboxTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name).resolve()
        self.mac, self.wsl = [self.base / machine / "private notes" for machine in (MAC, WSL)]
        for root in (self.mac, self.wsl):
            settings = root.parent / "codex-workflows/resources.json"
            settings.parent.mkdir(parents=True)
            settings.write_text(json.dumps({"knowledge_root": str(root)}))
            root.mkdir()
        self.packet = self.mac / "projects" / PACKET
        self.packet.parent.mkdir(parents=True)
        self.packet.write_text("Actual work stays in the project.")
        self.packet.with_name("SHA256SUMS").write_text("manifest v1")

    def invoke(self, machine, *args, refused=False):
        proc = subprocess.run([sys.executable, "-c", RUN, machine, str(SCRIPT), *args],
                              env=dict(os.environ, XDG_CONFIG_HOME=str(self.base / machine)),
                              cwd=self.base, capture_output=True, text=True)
        self.assertEqual(proc.returncode == 0, not refused, proc)
        self.assertNotIn("Traceback", proc.stderr)
        if not refused:
            return json.loads(proc.stdout)
        return proc.stderr

    def send(self):
        self.invoke(MAC, "send", "one", PACKET, "Two returns. Wait for authorization.")
        shutil.copytree(self.mac, self.wsl, dirs_exist_ok=True)

    def test_independent_returns_and_reconciliation(self):
        self.assertIn("sync", self.invoke(WSL, refused=True))
        self.assertFalse((self.wsl / "requests").exists())
        self.send()
        self.invoke(MAC, "send", "one", PACKET, "replacement", refused=True)
        before = list(self.wsl.rglob("*"))
        queue = self.invoke(WSL)
        self.assertEqual(queue["machine"], "wsl")
        self.assertEqual(queue["requests"][0]["state"], "new")
        self.assertEqual(self.invoke(WSL), queue)
        self.invoke(WSL, "check", "one")
        self.assertEqual(list(self.wsl.rglob("*")), before)
        self.invoke(MAC, "reply", "one", "started", "wrong laptop", refused=True)
        self.invoke(WSL, "reply", "one", "started", "user approved")
        self.invoke(WSL, "reply", "one", "started", "duplicate", refused=True)
        self.invoke(WSL, "reply", "one", "result", "missing path", refused=True)
        report = self.wsl / "projects" / RETURN
        report.parent.mkdir()
        report.write_text("first")
        self.invoke(WSL, "reply", "one", "result", "first finding", "--file", RETURN)
        self.invoke(WSL, "reply", "one", "blocked", "timing deferred")
        shutil.copytree(self.wsl, self.mac, dirs_exist_ok=True)
        item = self.invoke(MAC, "check", "one")
        self.assertEqual(item["state"], "blocked")
        self.assertEqual(item["replies"][1]["result"]["path"], RETURN)
        self.invoke(MAC, "close", "one", "too early", refused=True)
        self.invoke(WSL, "reply", "one", "started", "resumed")
        second = "example/repo/replay.md"
        (self.wsl / "projects" / second).write_text("second")
        self.invoke(WSL, "reply", "one", "result", "second finding", "--file", second)
        self.invoke(WSL, "reply", "one", "done", "jobs stopped")
        self.invoke(WSL, "close", "one", "wrong laptop", refused=True)
        shutil.copytree(self.wsl / "requests", self.mac / "requests", dirs_exist_ok=True)
        self.invoke(MAC, "close", "one", "waiting for second file", refused=True)
        shutil.copytree(self.wsl / "projects", self.mac / "projects", dirs_exist_ok=True)
        self.invoke(MAC, "close", "one", "adopted first finding only")
        self.assertEqual(self.invoke(MAC)["requests"], [])
        self.assertEqual(self.invoke(MAC, "list", "--all")["requests"][0]["state"], "closed")

    def test_close_rechecks_completed_packet_and_manifest(self):
        self.send()
        self.invoke(WSL, "reply", "one", "started", "approved")
        self.invoke(WSL, "reply", "one", "done", "finished")
        shutil.copytree(self.wsl / "requests", self.mac / "requests", dirs_exist_ok=True)
        for path in (self.packet, self.packet.with_name("SHA256SUMS")):
            original = path.read_bytes()
            path.write_text("changed since completion")
            error = self.invoke(MAC, "close", "one", "reviewed", refused=True)
            self.assertIn("Changed document or manifest", error)
            self.assertFalse((self.mac / "requests/one/resolution.json").exists())
            self.assertEqual(self.invoke(MAC)["requests"][0]["state"], "done")
            path.write_bytes(original)
        self.invoke(MAC, "close", "one", "reconciled")

    def test_both_directions_and_late_reply(self):
        self.send()
        other = self.wsl / "projects/example/other/note.md"
        other.parent.mkdir()
        other.write_text("other project")
        self.invoke(WSL, "send", "two", "example/other/note.md", "review")
        shutil.copytree(self.wsl, self.mac, dirs_exist_ok=True)
        self.assertEqual(len(self.invoke(MAC)["requests"]), 2)
        item, = self.invoke(MAC, "list", "--project", "example/other")["requests"]
        self.assertEqual(item["sender"], "wsl")
        self.invoke(MAC, "reply", "two", "declined", "superseded")
        self.invoke(WSL, "withdraw", "one", "wrong laptop", refused=True)
        self.packet.unlink()
        self.invoke(MAC, "withdraw", "one", "superseded")
        self.invoke(WSL, "reply", "one", "started", "before withdrawal synced")
        shutil.copytree(self.mac, self.wsl, dirs_exist_ok=True)
        self.assertIn("Incomplete", self.invoke(WSL, refused=True))
        other.unlink()
        self.invoke(WSL, "close", "two", "acknowledged")

    def test_drift_and_conflict(self):
        self.send()
        packet = self.wsl / "projects" / PACKET
        packet.with_name("SHA256SUMS").write_text("different manifest")
        self.invoke(WSL, "check", "one", refused=True)
        self.invoke(WSL, "reply", "one", "started", "drift", refused=True)
        packet.with_name("SHA256SUMS").write_text("manifest v1")
        packet.write_text("different packet")
        self.invoke(WSL, "check", "one", refused=True)
        folder = self.wsl / "requests/one"
        self.assertFalse((folder / "reply-1.json").exists())
        conflict = folder / "request (conflicted copy).json"
        conflict.write_text("{}")
        self.assertIn("Incomplete", self.invoke(WSL, refused=True))
        self.invoke(WSL, "reply", "one", "blocked", "conflict", refused=True)

    def test_private_paths_and_missing_root(self):
        self.invoke(MAC, "send", "../escape", PACKET, "bad id", refused=True)
        self.invoke(MAC, "send", "one", "example/repo/../../outside", "bad path", refused=True)
        link = self.packet.parent / "linked.md"
        link.symlink_to(self.packet)
        self.invoke(MAC, "send", "one", PACKET.replace("README.md", "linked.md"), "link", refused=True)
        self.assertFalse((self.mac / "requests").exists())
        (self.mac / "requests").symlink_to(self.wsl)
        self.invoke(MAC, "send", "one", PACKET, "linked inbox", refused=True)
        self.wsl.rmdir()
        self.invoke(WSL, refused=True)
        self.assertFalse(self.wsl.exists())


if __name__ == "__main__":
    unittest.main()
