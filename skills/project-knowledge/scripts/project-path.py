"""Print this checkout's private project directory or the shared root. Never create it."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys


def git(*args):
    return subprocess.run(
        ["git", *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True
    ).stdout.strip()


def project():
    key = git("config", "--local", "--get", "codex-workflows.project")
    if not key:
        remote = git("remote", "get-url", "origin")
        match = re.fullmatch(
            r"(?:https://(?:www\.)?github\.com/|git@github\.com:|ssh://git@github\.com/)([^/]+/[^/]+)/?",
            remote,
            re.IGNORECASE,
        )
        if not match:
            sys.exit("Unknown origin. Set a private owner/repository key in local Git config.")
        key = re.sub(r"\.git$", "", match[1], flags=re.IGNORECASE).lower()
    if not re.fullmatch(r"[a-z0-9_-][a-z0-9._-]*/[a-z0-9_-][a-z0-9._-]*", key):
        sys.exit("Expected a lowercase owner/repository key in codex-workflows.project.")
    return key


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", action="store_true", help="resolve knowledge_root without a checkout")
    args = parser.parse_args()
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    if not config.is_absolute():
        sys.exit("Use an absolute XDG_CONFIG_HOME for private project settings.")
    settings = json.loads((config / "codex-workflows/resources.json").read_text())
    root = Path(settings.get("knowledge_root", ""))
    if not root.is_absolute() or not root.is_dir():
        sys.exit("Private knowledge_root is absent or unavailable.")
    root = root.resolve(strict=True)
    folder = root if args.root else root / "projects" / project()
    if folder.resolve() != folder:
        sys.exit("Refusing a linked project path.")
    for directory in (folder, *folder.parents):
        marker = directory / ".git"
        if marker.exists():
            sys.exit(f"Refusing private project path. Found a Git marker at {marker}.")
    if any(p.exists() and not p.is_dir() for p in [folder, *folder.parents]):
        sys.exit("The private project path is occupied by a file.")
    print(folder)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TypeError, AttributeError, RuntimeError):
        sys.exit("Cannot resolve private project. Check resources.json and repository access.")
