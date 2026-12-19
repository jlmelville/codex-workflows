"""List private handoffs or append a decision for a reviewed version."""

import argparse
from datetime import date
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys


RESOLVER = Path(__file__).resolve().parents[2] / "planning-workflow/scripts/project-path.py"
STATES = ("done", "pending", "parked")
NOTE = re.compile(r"[a-zA-Z0-9][\w.-]*-\d{4}-\d{2}-\d{2}\.md")


def inventory(folder):
    versions = {}
    for path in sorted(folder.iterdir()):
        if not NOTE.fullmatch(path.name) or path.name.startswith("morning-handoffs-"):
            continue
        if path.is_symlink() or not path.is_file():
            sys.exit(f"Expected a regular handoff file: {path.name}")
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        versions.setdefault(digest, []).append(path.name)
    return versions


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--record", nargs=3, metavar=("SHA256", "STATE", "REASON"),
                        help="append done, pending or parked with evidence or a revisit condition")
    args = parser.parse_args()
    folder = Path(subprocess.check_output([sys.executable, str(RESOLVER)], text=True).rstrip("\n"))
    versions = inventory(folder)
    log = folder / "HANDOFF-REVIEWS.md"
    if log.is_symlink() or (log.exists() and not log.is_file()):
        sys.exit("Expected a regular private review log.")
    latest = {}
    history = log.read_text(encoding="utf-8") if log.exists() else ""
    for line in history.splitlines():
        fields = line.split(maxsplit=3)
        if len(fields) == 4 and fields[0] == "-" and fields[2] in STATES:
            _, digest, state, detail = fields
            latest[digest] = (state, detail)

    if not args.record:
        queue = []
        for digest, names in versions.items():
            state, detail = latest.get(digest, ("new", ""))
            if state != "done":
                queue.append(dict(files=names, sha256=digest, state=state, previous=detail))
        print(json.dumps(dict(project=str(folder), queue=queue), indent=2))
        return

    digest, state, reason = args.record
    if digest not in versions:
        parser.error("Missing or changed handoff. Scan again before recording.")
    if state not in STATES or not reason.strip():
        parser.error("Supply done, pending or parked and a nonempty reason.")
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    names = ", ".join(versions[digest])
    summary = " ".join(reason.split())
    row = f"- {digest} {state} {date.today()} {revision} {names} — {summary}\n"
    fd = os.open(log, os.O_APPEND | os.O_CREAT | os.O_WRONLY | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "a", encoding="utf-8") as stream:
        separator = "\n" if history and not history.endswith("\n") else ""
        stream.write(separator + row)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Cannot process private handoffs: {error}")
