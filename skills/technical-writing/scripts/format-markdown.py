#!/usr/bin/env python3
"""Normalize standalone Markdown prose to 100 characters with Python 3 and uvx."""

import argparse
from itertools import zip_longest
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


FLAVORS = {".md": "standard", ".markdown": "standard", ".rmd": "pandoc", ".qmd": "quarto"}
COMMAND = [
    "uvx", "--no-config", "--quiet", "--no-progress", "rumdl@0.5.0",
    "fmt", "--silent", "--no-cache", "--no-config",
    "--config", "MD013.line-length=100",
    "--config", 'MD013.length-mode="chars"',
    "--config", "MD013.reflow=true",
    "--config", 'MD013.reflow-mode="normalize"',
    "--config", "MD013.code-blocks=false",
    "--config", "MD013.math-blocks=false",
]


def news_end(source):
    """Stop at the next top-level heading, even if an older release uses another title."""
    header = re.match(rb"# [\w.-]+ (?:\d[\d.-]*\b|\(development version\))", source)
    if not header:
        raise ValueError("expected NEWS.md to start with '# package version' or '# package (development version)'")
    fence = None
    for match in re.finditer(rb"(?m)^ {0,3}(`{3,}|~{3,}|#{1,6}(?=[ \t])|=+)(.*)$", source):
        marker, rest = match.groups()
        if fence:
            if marker.startswith(fence) and not rest.strip():
                fence = None
        elif marker.startswith((b"`", b"~")):
            fence = marker
        elif marker == b"#" and match.start():
            return match.start()
        elif (marker.startswith(b"=") and not rest.strip()) or (
            marker.startswith(b"##")
            and re.search(rb"\b\d+\.\d+", rest)
            # Upgrade instructions cite an older version inside the current release.
            and not re.fullmatch(rb"[ \t]+Upgrading from[ \t]+\d+(?:[.-]\d+)+\s*", rest, re.I)
        ):
            raise ValueError("ambiguous NEWS.md release boundary; use top-level # release headings")
    if fence:
        raise ValueError("unclosed code fence in NEWS.md")
    return len(source)


# rumdl can fold '...'-terminated YAML, display math and Pandoc simple table rows
# into prose. Give it a block boundary in place of each such block.
PROTECTED = re.compile(
    rb"\A---[ \t]*\r?\n.*?^(?:---|\.\.\.)[ \t]*\r?$"
    rb"|^ *\$\$.*?\$\$[ \t]*\r?$"
    rb"|^ *\\begin\{([^}\n]+)\}.*?\\end\{\1\}[ \t]*\r?$"
    rb"|^(?:[^\n]+\n)? *-{2,}(?: +-+)+ *\r?$(?:\n[^\n\r]+\r?)*",
    re.MULTILINE | re.DOTALL,
)
PLACEHOLDER = b"<!-- format-markdown:protected -->"
CODE = re.compile(rb"(?<!`)(`+)(?!`)(.*?)(?<!`)\1(?!`)", re.DOTALL)


def words(source):
    # Reflow can add or remove repeated blockquote prefixes. Keep explicit hard breaks.
    text = re.sub(rb"(?m)^ {0,3}(?:> ?)+", b"", source)
    return re.sub(rb"(?: {2,}|\\)\r?\n", b" \0 ", text).split()


def format_body(path, body, news):
    rules = ["--enable", "MD013"]
    if news:
        rules = ["--enable", "MD013,MD076", "--config", 'MD076.style="tight"']
    flavor = FLAVORS[path.suffix.lower()]
    command = [*COMMAND, *rules, "--flavor", flavor, f"--stdin-filename={path}", "-"]
    if PLACEHOLDER in body:
        raise ValueError("reserved protection marker in input")
    blocks = []

    def protect(match):
        blocks.append(match.group())
        return PLACEHOLDER

    masked = PROTECTED.sub(protect, body)
    result = subprocess.run(command, input=masked, stdout=subprocess.PIPE)
    if result.returncode:
        raise ValueError(f"rumdl via uvx failed (exit {result.returncode})")
    # Remove single spaces left by reflow without touching unchanged lines or hard breaks.
    original_lines = set(masked.splitlines())
    output = re.sub(rb"(?m)^.*[^ \t] (?=\r?$)",
                    lambda m: m[0] if m[0] in original_lines else m[0][:-1], result.stdout)
    if output.count(PLACEHOLDER) != len(blocks) or words(masked) != words(output):
        raise ValueError("reflow changed words, hard breaks or protected blocks")

    def restore(text):
        replacements = iter(blocks)
        return re.sub(PLACEHOLDER, lambda _: next(replacements), text)

    # Ordinary Markdown renders a newline inside an inline code span as a space.
    # In executable documents joining a line after a comment can disable code.
    if flavor != "standard":
        for before, after in zip_longest(CODE.finditer(masked), CODE.finditer(output)):
            if before is None or after is None or before[0] != after[0]:
                prefix = restore(masked[:before.start()]) if before else restore(output[:after.start()])
                line = prefix.count(b"\n") + 1
                location = f"line {line}" if before else f"output line {line}"
                raise ValueError(f"{location}: reflow changed code; preserve the original or reformat manually")
    return restore(output)


def prepare(path):
    if path.suffix.lower() not in FLAVORS or path.is_symlink() or not path.is_file():
        raise ValueError("expected a regular Markdown file (.md, .markdown, .Rmd or .qmd)")
    original = path.read_bytes()
    bom = b"\xef\xbb\xbf" if original.startswith(b"\xef\xbb\xbf") else b""
    source = original[len(bom):]
    news = path.name.lower() == "news.md"
    end = news_end(source) if news else len(source)
    body = source[:end]
    body.decode("utf-8")
    formatted = format_body(path, body, news)
    if formatted != body and format_body(path, formatted, news) != formatted:
        raise ValueError("formatting did not stabilize")
    return original, bom + formatted + source[end:]


def replace(path, content):
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as stream:
            temporary = Path(stream.name)
            stream.write(content)
        shutil.copymode(path, temporary)
        os.replace(temporary, path)
    finally:
        if temporary:
            temporary.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False, epilog=(
        "Only the newest NEWS.md entry is formatted. Exit 0 on success, 1 for formatting "
        "needed in check mode, 2 for invalid input, unsafe changes or tool failures."))
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true", help="report changes without writing")
    mode.add_argument("--write", action="store_true", help="apply changes after validating all files")
    parser.add_argument("--tracked", action="store_true", help="select all Git-tracked Markdown here")
    parser.add_argument("files", nargs="*", type=Path)
    args = parser.parse_args()
    if args.tracked == bool(args.files):
        parser.error("supply Markdown files or --tracked")
    try:
        if args.tracked:
            listing = subprocess.check_output(["git", "ls-files", "-z"])
            files = (Path(os.fsdecode(name)) for name in listing.split(b"\0") if name)
            args.files = [path for path in files if path.suffix.lower() in FLAVORS]
            if not args.files:
                parser.error("no tracked Markdown files found")
        changes = {}
        for path in dict.fromkeys(args.files):
            try:
                original, formatted = prepare(path)
            except (OSError, ValueError) as error:
                raise ValueError(f"{path}: {error}") from error
            if original != formatted:
                changes[path] = original, formatted
        if args.write:
            for path, (original, _) in changes.items():
                if path.is_symlink() or path.read_bytes() != original:
                    raise ValueError(f"{path}: changed during formatting")
        for path, (original, formatted) in changes.items():
            if args.write:
                replace(path, formatted)
                print(f"Formatted {path}")
            else:
                lines = zip_longest(original.splitlines(True), formatted.splitlines(True))
                first = next(i for i, (a, b) in enumerate(lines, 1) if a != b)
                print(f"{path}:{first}: would reflow Markdown (run with --write)")
        return int(args.check and bool(changes))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"format-markdown: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
