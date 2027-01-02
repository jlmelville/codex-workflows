# Format standalone Markdown

Normalize prose to 100 characters, including short lines that can take another word. Check edited
sources across languages, including project instructions, READMEs, docs, articles, vignettes, CRAN
comments and NEWS. Leave generated output to its generator. Use the host source width for embedded
documentation, counting indentation and comment prefixes. Use language tools such as Air for code.

From the project checkout, run the installed helper with Python 3 and uvx (from uv). No R
installation is needed. uvx may contact the registry to refresh its cache. With the pinned rumdl
release cached, set `UV_OFFLINE=1` to work offline.

```sh
formatter="${HOME}/.agents/skills/technical-writing/scripts/format-markdown.py"
python3 "$formatter" --check README.md AGENTS.md
python3 "$formatter" --write README.md
git diff -- README.md
python3 "$formatter" --check README.md
```

Pass individual UTF-8 files (`.md`, `.markdown`, `.Rmd`, `.qmd`) or use `--check --tracked` for all
tracked Markdown under the current directory. Exit 1 means formatting is needed. Exit 2 means
invalid input, unsafe output or a tool failure. Use only `--check` for reviews. For authorized
edits, apply `--write` to the intended files and check again. If a file has unrelated drift, format
a temporary copy and take only the relevant changes.

For `NEWS.md`, start with `# package 1.2.3` or `# package (development version)`. Only the first
entry gets reflow and tight list spacing. The next top-level heading starts the untouched history.
Check the boundary before using this on a different release layout.

Review the diff for hard breaks, links, tables, metadata, code and math. Long indivisible links and
protected blocks can exceed the target. For unusual syntax, compare parsed or rendered output. Keep
deliberately fixed passages between `<!-- rumdl-disable MD013 -->` and
`<!-- rumdl-enable MD013 -->`. For R Markdown, follow the
[article checks](../../r-docs-pkgdown/references/rmarkdown-editing.md#mechanical-reflow).
