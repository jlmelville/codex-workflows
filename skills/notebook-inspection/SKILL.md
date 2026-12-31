---
name: notebook-inspection
description: Inspect, search, or edit Jupyter notebook cells and selected outputs without loading bulky raw .ipynb JSON. Use when notebook content or stored results are part of the task.
---

# Notebook Inspection

Use this skill to work with notebooks through their source cells first, not
through raw JSON dumps.

## Default Rule

Do not read an entire `.ipynb` file directly unless the task specifically
requires notebook outputs or metadata. Jupyter notebooks are JSON and often
contain large outputs, embedded images, base64 data, Plotly HTML, widget state,
execution metadata, and other context noise.

Prefer the bundled script:

```sh
python3 "${HOME}/.agents/skills/notebook-inspection/scripts/notebook_inspect.py" <command> ...
```

The inspector uses only the Python standard library. Run it with `python3` even in a uv project.
For notebook execution that needs project dependencies, use the project's configured interpreter.

## First Pass

1. Identify relevant notebooks:

   ```sh
   rg --files -g '*.ipynb'
   ```

2. Inspect notebook size and output burden before opening large files:

   ```sh
   python3 "${HOME}/.agents/skills/notebook-inspection/scripts/notebook_inspect.py" stats notebooks
   ```

3. Inspect code cells only:

   ```sh
   python3 "${HOME}/.agents/skills/notebook-inspection/scripts/notebook_inspect.py" cells --type code path/to/notebook.ipynb
   ```

4. Inspect markdown cells only when prose, headings, or explanations matter:

   ```sh
   python3 "${HOME}/.agents/skills/notebook-inspection/scripts/notebook_inspect.py" cells --type markdown path/to/notebook.ipynb
   ```

5. Read outputs only when the user asks about rendered figures, stored results,
   error tracebacks, visual notebook state, or cleaning outputs.

## Searching

For broad source searches where notebooks are not the target, exclude raw
notebook JSON so embedded base64 images or HTML output do not flood the result:

```sh
rg -n -g '!*.ipynb' "symbol_or_text" path/to/search
```

Search notebook source cells instead of raw JSON:

```sh
python3 "${HOME}/.agents/skills/notebook-inspection/scripts/notebook_inspect.py" search "symbol_or_text" notebooks
```

Use `--type markdown` when searching prose and `--type all` when both code and
markdown are relevant. Directory searches and statistics skip `.ipynb_checkpoints`
subdirectories. Pass a checkpoint file directly to inspect it.

`cells`, `search` and `outputs` replace inline base64 image data with `[image data omitted]`
for display. `outputs` applies its text limit after this replacement.
They follow line breaks inside quoted, parenthesized or angle-bracketed image URLs. For bare URLs,
they stop at the first line break to preserve following prose.
Search matches the full source, including omitted data. Use `--full-source` on `cells` or `search`
when you need the encoded image itself.

All commands continue through valid inputs and exit 2
if any target cannot be discovered, read, or parsed, or an inspection command
finds malformed notebook structure. Search exits 0 for a clean match and 1 for
a clean no-match scan. Empty directories are reported explicitly; `stats` exits
0 and `search` exits 1. Do not treat partial output as a clean scan.

## Outputs

Distinguish current source, stored outputs, clean-kernel execution, published
files, and narrative claims. Stored output supports current source only when
provenance connects them; execution order or a successful parse alone does not
establish that connection. State which boundary the available evidence covers.

Only inspect outputs when necessary. Start with text streams, tracebacks, and
small text/plain or text/markdown payloads:

```sh
python3 "${HOME}/.agents/skills/notebook-inspection/scripts/notebook_inspect.py" outputs path/to/notebook.ipynb
```

Do not copy large base64 strings, embedded JavaScript, Plotly blobs, widget
state, or binary image data into chat, plans, or source comments. Summarize that
such outputs exist instead.
The inspector lists omitted MIME keys even when an output also has printable
text; those keys disclose an uninspected representation, not its content.

## Editing

Prefer changing reusable library code and keeping notebooks thin. If the
notebook itself must change:

- edit the smallest relevant set of cells;
- preserve intentional narrative text, figure captions, and parameter choices;
- do not normalize formatting across the whole notebook unless formatting is
  the task.

For factual corrections, edit from the original prose and review the text changes separately
from regenerated outputs. Check for added or lost judgments attributed to the author. Describe
the corrected experiment directly. Include its history only where readers need it to interpret
the results.

After editing, validate notebook JSON:

```sh
python3 "${HOME}/.agents/skills/notebook-inspection/scripts/notebook_inspect.py" validate path/to/notebook.ipynb
```

`validate` checks JSON parsing only. Inspection commands check the minimal cell
and output structure they consume; neither establishes full notebook-schema
validity or execution. Use the repository's schema validator when required.

If the repo has notebook execution tooling, use it when execution is required.
Otherwise do not claim the notebook was executed.

## Generated Artifacts

Treat notebooks, plots, generated markdown, and example outputs as artifacts,
not as the primary implementation surface.

- Inspect only artifacts relevant to the task.
- Avoid committing large regenerated outputs unless the user asks or repo
  convention requires it.
- Prefer fixtures or small synthetic data for tests.
- If external data is required, document where it is expected to live and how
  failure should look when it is missing.
- Make generated plots deterministic when practical by recording commands, data
  sources, random seeds, and important parameters.

## Cleaning Outputs

Do not strip notebook outputs unless the user asks or repo convention requires
it. Prefer the repo's existing notebook tooling when present. If no tooling
exists, use a small script that clears outputs, execution counts, and associated
execution metadata while preserving unrelated metadata, then validate that the
notebook still parses. Account for downstream cells whose stored outputs depend
on invalidated source or state; clearing only the edited cell may leave stale
results elsewhere. This does not make full notebook execution mandatory.

## Validation Choices

Use code-level tests when they prove the behavior. Execute notebooks only when
the notebook is itself the artifact being fixed or demonstrated. For a method
demo, verify that the input exercises the advertised behavior and trace the
displayed result back to that call. Plotting saved output can validate a viewer
but leaves the method untested. If execution depends on optional data or
long-running computation, state that limitation and run a smaller reproducer
or focused test instead.

When a public notebook promises to fetch its inputs, test the documented download
with the notebook's own client and a fresh temporary cache before claiming it works for a
new reader. If you use a local substitute, report which downstream steps it
verified and whether the public download succeeded, failed or remains untested.

If readers can substitute their own data, follow those instructions in a fresh
kernel with a small replacement input and no example files or saved results.
Check that the documented calls use the new input. Estimate the cost of any
example calculations still on that path at the intended input size.

When reusing row positions across separately saved arrays, verify correspondence using evidence
tied to the array contents. Matching IDs in separate label tables can survive a feature-only row
permutation. Use a check capable of detecting that mismatch and limit conclusions to the artifacts
checked.

When testing whether a notebook preserves existing work, seed isolated output paths
with disposable files under the names the cells use. Check what survives a failure
before retrying. An empty directory can hide unintended deletion.

## Published research and format changes

For a collection, distinguish current recipes, working notes and published snapshots.
Compare the publication list with the actual rendered pages. Verify asset and source
links, readable figure labels, text alternatives and a static fallback for interactions
that require a kernel. Check whether a pull request builds the site and what can deploy it.

Separate evidence for a saved rendering, a clean replay and the scientific claim.
Use out-of-order counters, repeated assignments and stale imports to select a small
replay. Run only appropriate cells with isolated output paths after inspecting side
effects. Keep historical outputs intact when checking the current API.

Before recommending a reactive format, convert a small example and a stateful one in
temporary storage. Check redefinitions, mutation, expensive cells and writes that
could repeat. Exercise an actual interaction or clean run and the intended publication
path before treating conversion as successful. Prefer a read-only view over saved
results when interactivity is the only missing feature.
