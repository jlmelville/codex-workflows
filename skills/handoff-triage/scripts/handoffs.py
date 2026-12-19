"""List private handoffs or append a decision for a reviewed version."""

import argparse
from datetime import date
import fcntl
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


def review_queue(folder, history):
    reviews = {}
    for line in history.splitlines():
        fields = line.split(maxsplit=3)
        if len(fields) == 4 and fields[0] == "-" and fields[2] in STATES:
            _, digest, state, detail = fields
            reviews.setdefault(digest, []).append(dict(state=state, detail=detail))

    for digest, names in inventory(folder).items():
        prior = reviews.get(digest, [])
        state = prior[-1]["state"] if prior else "new"
        if state == "done":
            continue
        # Another decision on this note matters even if its state label stayed the same.
        token = hashlib.sha256(json.dumps([digest, prior]).encode()).hexdigest()
        yield dict(files=names, sha256=digest, state=state, reviews=prior, review_token=token)


def reviewed_item(folder, history, token):
    for item in review_queue(folder, history):
        if item["review_token"] == token:
            return item
    raise ValueError("Handoff or review changed. Rescan and reconcile before recording.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--record", nargs=3, metavar=("REVIEW_TOKEN", "STATE", "REASON"),
                        help="use the scanned review_token to append done, pending or parked "
                             "with findings and any remaining question")
    args = parser.parse_args()
    folder = Path(subprocess.check_output([sys.executable, str(RESOLVER)], text=True).rstrip("\n"))
    log = folder / "HANDOFF-REVIEWS.md"
    if log.is_symlink() or (log.exists() and not log.is_file()):
        sys.exit("Expected a regular private review log.")

    if not args.record:
        history = log.read_text(encoding="utf-8") if log.exists() else ""
        queue = list(review_queue(folder, history))
        print(json.dumps(dict(project=str(folder), queue=queue), indent=2))
        return

    token, state, reason = args.record
    if state not in STATES or not reason.strip():
        parser.error("Supply done, pending or parked and a nonempty reason.")
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    summary = " ".join(reason.split())
    if not log.exists():
        reviewed_item(folder, "", token)  # Reject stale input before creating the first log.
    fd = os.open(log, os.O_APPEND | os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "r+", encoding="utf-8") as stream:
        fcntl.flock(stream, fcntl.LOCK_EX)
        history = stream.read()
        item = reviewed_item(folder, history, token)
        names = ", ".join(item["files"])
        row = f"- {item['sha256']} {state} {date.today()} {revision} {names} — {summary}\n"
        separator = "\n" if history and not history.endswith("\n") else ""
        stream.write(separator + row)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Cannot process private handoffs: {error}")
