"""Exchange research pointers between a Mac and WSL. No command runs the work."""

import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import platform
import re
import subprocess
import sys


RESOLVER = Path(__file__).resolve().parents[2] / "planning-workflow/scripts/project-path.py"
PEER = {"mac": "wsl", "wsl": "mac"}
ID = re.compile(r"[a-z0-9][a-z0-9-]*")
# Each recipient update is a new file. Only the first writer can pick up a request locally.
REPLIES = {
    "new": ("started", "blocked", "declined"),
    "started": ("result", "blocked", "done"),
    "result": ("result", "blocked", "done"),
    "blocked": ("started", "declined"),
    "done": (),
    "declined": (),
}


def machine():
    if platform.system() == "Darwin":
        return "mac"
    if platform.system() == "Linux" and "microsoft" in platform.release().lower():
        return "wsl"
    raise ValueError("Run on macOS or inside WSL using its Linux Python and settings.")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def private_path(root, *parts):
    path = root.joinpath(*parts)
    require(path.resolve() == path and root in path.parents and
            not any((p / ".git").exists() for p in (path, *path.parents)),
            f"Expected a private, unlinked path under {root}: {path}")
    return path


def digest(path):
    require(path.is_file(), f"Missing file, check sync: {path}")
    return hashlib.sha256(path.read_bytes()).hexdigest()


def pointer(root, name):
    parts = name.split("/")
    require(len(parts) >= 3 and not any(p in ("", ".", "..") for p in parts)
            and "\\" not in name, "Use owner/repository/path below projects/.")
    file = private_path(root, "projects", *parts)
    data = dict(path=name, sha256=digest(file))
    manifest = file.with_name("SHA256SUMS")
    if manifest.exists():
        data["manifest_sha256"] = digest(private_path(root, manifest))
    return data


def write(path, **fields):
    data = dict(time=datetime.now(timezone.utc).isoformat(timespec="seconds"), **fields)
    with path.open("x", encoding="utf-8") as stream:
        stream.write(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def read(folder):
    require(ID.fullmatch(folder.name) and folder.is_dir() and not folder.is_symlink(),
            f"Unexpected inbox entry: {folder.name}")
    files = {p.name: p for p in folder.iterdir() if p.name != ".DS_Store"}

    def take(name):
        path = files.pop(name, None)
        require(path and path.is_file() and not path.is_symlink(), f"Missing or invalid {name}")
        return json.loads(path.read_text(encoding="utf-8"))

    request = take("request.json")
    require(request["sender"] in PEER and request["packet"]["path"] and request["note"],
            "Incomplete request")
    state = "new"
    replies = []
    while f"reply-{len(replies) + 1}.json" in files:
        reply = take(f"reply-{len(replies) + 1}.json")
        require(reply["state"] in REPLIES[state] and reply["note"], "Invalid reply sequence")
        replies.append(reply)
        state = reply["state"]
    item = dict(id=folder.name, **request, replies=replies, state=state)
    if "resolution.json" in files:
        resolution = take("resolution.json")
        require(resolution["replies"] == len(replies), "Reply count changed after resolution")
        require(resolution["state"] in ("closed", "withdrawn"), "Invalid resolution")
        item.update(state=resolution["state"], resolution=resolution)
    require(not files, f"Unexpected or out-of-order files: {', '.join(files)}")
    return item


def verify(root, ref):
    actual = pointer(root, ref["path"])
    require(actual == ref, f"Changed document or manifest, check sync and reconcile: {ref['path']}")


def scan(root, inbox, host, args):
    items, problems = [], {}
    for folder in sorted(inbox.iterdir()):
        if folder.name == ".DS_Store":
            continue
        try:
            item = read(folder)
            if "resolution" in item and not args.all:
                continue
            if args.project and not item["packet"]["path"].startswith(args.project + "/"):
                continue
            items.append(item)
        except (OSError, ValueError, KeyError, TypeError) as error:
            problems[folder.name] = str(error)
    print(json.dumps(dict(machine=host, projects=str(root / "projects"), requests=items,
                          problems=problems), indent=2, ensure_ascii=False))
    if problems:
        sys.exit("Incomplete scan. Check sync and resolve conflicting copies before acting.")


def run(root, host, args):
    inbox = private_path(root, "requests")
    if args.command == "send":
        packet = pointer(root, args.packet)
        inbox.mkdir(mode=0o700, exist_ok=True)
        folder = inbox / args.id
        folder.mkdir(mode=0o700)
        write(folder / "request.json", sender=host, packet=packet, note=args.note)
    elif not inbox.is_dir():
        raise ValueError("No shared requests directory visible. Check setup and sync before inferring an empty inbox.")
    elif args.command in (None, "list"):
        return scan(root, inbox, host, args)
    else:
        folder = private_path(root, "requests", args.id)
        item = read(folder)
        require("resolution" not in item, "Already resolved")
        count = len(item["replies"])
        if args.command == "reply":
            require(item["sender"] == PEER[host], "Only the recipient may reply")
            require(args.state in REPLIES[item["state"]], f"Cannot mark {item['state']} as {args.state}")
            if args.state == "started":
                verify(root, item["packet"])
            require(bool(args.file) == (args.state == "result"), "Supply a document only with result")
            extra = dict(result=pointer(root, args.file)) if args.file else {}
            write(folder / f"reply-{count + 1}.json", state=args.state, note=args.note, **extra)
        elif args.command in ("close", "withdraw"):
            require(item["sender"] == host, "Only the sender may resolve a request")
            if args.command == "close":
                require(item["state"] in ("done", "declined"), "Wait for completion or decline")
                verify_documents(root, item, include_packet=item["state"] == "done")
            write(folder / "resolution.json", state="closed" if args.command == "close" else "withdrawn",
                  replies=count, note=args.note)
        else:
            verify_documents(root, item)
    print(json.dumps(read(folder), indent=2, ensure_ascii=False))


def verify_documents(root, item, *, include_packet=True):
    if include_packet:
        verify(root, item["packet"])
    for reply in item["replies"]:
        if reply["state"] == "result":
            verify(root, reply["result"])


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog=(
        "Use a unique lowercase ID (letters, digits, hyphens). Paths are relative to projects/, "
        "including owner/repository. The helper pins the named document and any adjacent "
        "SHA256SUMS. Verify the payload separately. Never paste credentials or machine paths."))
    parser.set_defaults(project=None, all=False)
    commands = parser.add_subparsers(dest="command")
    listing = commands.add_parser("list", help="read both directions on this machine (default)")
    listing.add_argument("--all", action="store_true", help="include resolved requests")
    listing.add_argument("--project", metavar="OWNER/REPOSITORY")
    for command, help_text in (
        ("send", "post a private project packet to the other laptop"),
        ("check", "read and verify document and manifest identities for an open request"),
        ("reply", "record pickup, one return, a blocker, completion or decline as recipient"),
        ("close", "acknowledge a finished or declined request as sender"),
        ("withdraw", "withdraw as sender, without stopping any running process"),
    ):
        sub = commands.add_parser(command, help=help_text)
        sub.add_argument("id", metavar="ID")
        if command == "send":
            sub.add_argument("packet", metavar="PACKET")
        if command == "reply":
            sub.add_argument("state", choices=sorted(set().union(*REPLIES.values())))
            sub.add_argument("--file", help="result document, required for each result")
        if command != "check":
            sub.add_argument("note", metavar="NOTE")
    args = parser.parse_args()
    if not ID.fullmatch(getattr(args, "id", "list")) or not getattr(args, "note", "read").strip():
        parser.error("Expected a lowercase ID and nonempty note for updates")
    host = machine()
    root = Path(subprocess.check_output([sys.executable, str(RESOLVER), "--root"], text=True).rstrip("\n"))
    run(root, host, args)


if __name__ == "__main__":
    try:
        main()
    except FileExistsError as error:
        sys.exit(f"Already exists. Rescan before retrying: {error.filename}")
    except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError) as error:
        sys.exit(f"Inbox unavailable or update refused: {error}")
