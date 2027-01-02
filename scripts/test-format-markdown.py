#!/usr/bin/env python3
"""Exercise the installed formatter interface with real rumdl and Pandoc."""

import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "skills/technical-writing/scripts/format-markdown.py"


def render(source, flavor):
    # Pandoc does not understand knitr options. Only adapt the copy used for rendering.
    source = re.sub(rb"(?m)^```\{r[^}]*\}", b"```r", source)
    html = subprocess.check_output(
        ["pandoc", "--quiet", "-f", flavor, "-t", "html5", "--wrap=none", "--mathml"], input=source)
    # Compare rendered MathML, ignoring only the copy of the original TeX source.
    return re.sub(rb'<annotation encoding="application/x-tex">.*?</annotation>', b"", html, flags=re.S)


class MarkdownTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def invoke(self, status, *args, env=None):
        result = subprocess.run([sys.executable, SCRIPT, *args], cwd=self.root, env=env,
                                text=True, capture_output=True, timeout=60)
        self.assertEqual(status, result.returncode, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def check_round_trip(self, name, source, expected):
        path = self.root / name
        path.write_bytes(source)
        self.assertIn(name, self.invoke(1, "--check", name))
        self.assertEqual(source, path.read_bytes())
        self.invoke(0, "--write", name)
        self.assertEqual(expected, path.read_bytes())
        self.invoke(0, "--check", name)
        self.invoke(0, "--write", name)
        self.assertEqual(expected, path.read_bytes())

    def test_plain_markdown(self):
        # Only early breaks need fixing. Preserve ordinary loose lists and long URLs.
        source = (b"First line\ncontinues here.\n\n- First\n\n- Second\n\n"
                  b"Select `Save\nAs` to continue.\n\n"
                  b"Next  \nline\\\nagain.\n\n> short\n> quote.\n\n"
                  b"```python\nprint(  'a  b'  )\n```\n\n"
                  b"[link](https://example.org/" + b"x" * 110 + b")\n")
        expected = source.replace(b"line\ncontinues", b"line continues").replace(b"short\n> ", b"short ")
        expected = expected.replace(b"Save\nAs", b"Save As")
        self.check_round_trip("project guide.md", source, expected)
        self.assertEqual(render(source, "gfm"), render(expected, "gfm"))

    def test_late_break_at_100_characters(self):
        line = ("café " * 19 + "words").encode()
        self.check_round_trip("AGENTS.md", line + b" next.", line + b"\nnext.")

    def test_rmd(self):
        source = (b"---\ntitle: Example\nabstract: |\n  first line\n  second line\n...\n\n"
                  b"Early\nbreak with `r data$x` and $i =\nj$ and [a link](https://example.org).\n\n"
                  b"```{r demo, echo=FALSE}\n#| warning: false\nx<-  3\n```\n\n"
                  b"| item | value |\n| ---- | ----- |\n| a    | 1     |\n\n"
                  b"Header  Longer header\n------  --------------------\nHello   this is 7\nHi      this is 6\n\n"
                  b"$$\nA = B\n+ C\n$$\n\n\\begin{equation}\na + b\n= 1\n\\end{equation}\n")
        expected = source.replace(b"Early\n", b"Early ").replace(b"i =\nj", b"i = j")
        self.check_round_trip("article.Rmd", source, expected)
        html = render(source, "markdown")
        for tag in (b"<math", b"<table", b"<pre", b"<a href"):
            self.assertIn(tag, html)
        self.assertEqual(html, render(expected, "markdown"))

    def test_quarto(self):
        source = (b"---\ntitle: Demo\n---\n\n::: {.callout-note}\nEarly\nbreak.\n:::\n\n"
                  b"```{python}\n#| echo: false\ny  = 1\n```\n")
        self.check_round_trip("notes.qmd", source, source.replace(b"Early\n", b"Early "))

    def test_news(self):
        current = (b"# pkg (development version)\n\n## Changes\n\n- First\n  item.\n\n- Second.\n\n"
                   b"```r\n# pkg 0.0.1\nx<- 2\n```\n\nLast\nwords.\n\n")
        expected = current.replace(b"First\n  ", b"First ").replace(b"\n\n- Second", b"\n- Second")
        expected = expected.replace(b"Last\n", b"Last ")
        history = b"# pkg 1.0.0\r\n\r\n- Keep\r\n  breaks.\r\n\r\n- Old.\r\n\r\n# pkg 0.1\n\nPast\nrelease."
        self.check_round_trip("NEWS.md", current + history, expected + history)
        # Only the active list intentionally loses its paragraph wrappers.
        loose = render(current, "gfm").replace(b"<li><p>", b"<li>").replace(b"</p></li>", b"</li>")
        self.assertEqual(loose, render(expected, "gfm"))

    def test_news_upgrade_notes_refer_to_the_previous_version(self):
        current = b"# demo 0.3.0\n\n## Upgrading from 0.2.5\n\n* New\n  default.\n\n"
        history = b"# demo 0.2.5\r\n\r\n* Old\r\n  default.\r\n"
        self.check_round_trip("NEWS.md", current + history,
                              current.replace(b"New\n  default", b"New default") + history)

    def test_news_gaps_alone_and_crlf(self):
        source = b"# demo 2.0.0\r\n\r\n* One.\r\n\r\n* Two.\r\n"
        self.check_round_trip("NEWS.md", source, source.replace(b"One.\r\n\r\n", b"One.\r\n"))

    def test_preflight_failure_leaves_batch_untouched(self):
        valid = self.root / "README.md"
        valid.write_bytes(b"Early\nbreak.\n")
        for name, data in (("code.R", b"x<-1"), ("bad.md", b"\xff"), ("NEWS.md", b"# Updates\n"),
                           ("unsafe.Rmd", b"Result `r a # explain\nb` here.\n"),
                           ("NEWS.md", b"# pkg 2.0\n\n## pkg 1.0\n\n- Older\n  release.\n")):
            with self.subTest(name=name, data=data):
                path = self.root / name
                path.write_bytes(data)
                self.assertIn(name, self.invoke(2, "--write", valid, path))
                self.assertEqual(data, path.read_bytes())
                self.assertEqual(b"Early\nbreak.\n", valid.read_bytes())
        self.invoke(2, valid)
        self.invoke(2, "--check", "--write", valid)
        self.invoke(2, "--write")

    def test_changed_code_reports_original_span_after_metadata(self):
        path = self.root / "article.Rmd"
        source = (b"---\ntitle: Demo\n---\n\nKeep `x`.\n\n"
                  b"Result `r a # explain\nb` here.\n")
        path.write_bytes(source)
        self.assertIn("article.Rmd: line 7:", self.invoke(2, "--write", path))
        self.assertEqual(source, path.read_bytes())

    def test_reflow_introduces_single_space_before_newline(self):
        path = self.root / "article.Rmd"
        source = b"Early\nbreak.\n\nNext  \nline.\n\n```r\nx <- 1 \n```\n"
        path.write_bytes(source)
        tool = self.root / "uvx"
        output = source.replace(b"Early\nbreak.", b"Early break. ")
        tool.write_bytes(b"#!/bin/sh\ncat <<'EOF'\n" + output + b"EOF\n")
        tool.chmod(0o755)
        self.invoke(0, "--write", path, env=dict(os.environ, PATH=f"{self.root}:{os.environ['PATH']}"))
        self.assertEqual(source.replace(b"Early\n", b"Early "), path.read_bytes())

    def test_failed_or_unsafe_tool(self):
        path = self.root / "README.md"
        path.write_bytes(b"A short\nline.\n")
        tool = self.root / "uvx"
        for command in ("exit 1", "echo altered"):
            tool.write_text("#!/bin/sh\n" + command + "\n")
            tool.chmod(0o755)
            self.assertIn(path.name, self.invoke(2, "--write", path, env=dict(os.environ, PATH=str(self.root))))
            self.assertEqual(b"A short\nline.\n", path.read_bytes())

    def test_tracked_only(self):
        subprocess.run(["git", "init", "-q"], cwd=self.root, check=True)
        (self.root / "untracked.md").write_bytes(b"Keep\nthis.\n")
        self.invoke(2, "--check", "--tracked")
        name = "guide 1.markdown"
        (self.root / name).write_bytes(b"Early\nbreak.\n")
        subprocess.run(["git", "add", name], cwd=self.root, check=True)
        self.assertIn(name, self.invoke(1, "--check", "--tracked"))
        self.invoke(0, "--write", "--tracked")
        self.invoke(0, "--check", "--tracked")
        self.assertEqual(b"Keep\nthis.\n", (self.root / "untracked.md").read_bytes())


if __name__ == "__main__":
    unittest.main()
