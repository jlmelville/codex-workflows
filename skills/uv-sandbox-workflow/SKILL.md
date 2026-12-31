---
name: uv-sandbox-workflow
description: Run uv and uvx reliably in Codex sandboxes. Use for writable cache, tool, and Python directories; network approval; uv run --with, uvx, sync, lock, or python; and read-only-cache or blocked-download failures.
---

# uv Sandbox Workflow

Use this before running `uv`, `uvx`, or `uv`-managed Python commands in a
Codex environment.

## First Command

Preserve configured `UV_*` locations and defaults where usable. Redirect only directories the
command needs to write but cannot. For the cache and tool directories, select the applicable
assignments with a writable temporary root:

```sh
export UV_CACHE_DIR="${TMPDIR:-/tmp}/uv-cache"
export UV_TOOL_DIR="${TMPDIR:-/tmp}/uv-tools"
```

Keep the managed Python directory for discovery even when it is read-only. Pointing
`UV_PYTHON_INSTALL_DIR` at an empty directory can hide installed interpreters offline.
If uv needs to install Python but cannot write to the configured location, set
`UV_PYTHON_INSTALL_DIR="${TMPDIR:-/tmp}/uv-python"` only for that invocation.

When shell state may not persist, apply the selected overrides on the same command. For example,
when only the cache is unwritable:

```sh
UV_CACHE_DIR="${TMPDIR:-/tmp}/uv-cache" \
uv --quiet --no-progress run --no-project --with pyyaml python script.py
```

## Network Decision

Use active network and approval policy. Run allowed downloads normally. When network restrictions
require approval and escalation is available, request it up front for likely downloads, including:

- `uv --quiet --no-progress run --no-project --with <package> ...`
- `uvx --quiet --no-progress <tool>` or
  `uv --quiet --no-progress tool run <tool>`
- project synchronization, dependency resolution, or adding packages
- `uv --quiet --no-progress python install`
- first use of a tool or dependency in a clean `/tmp` cache

A populated cache may permit a normal sandbox run. For network failures, retry with approval only
when required and available; otherwise use permitted access or report the acquisition blocker.

## Project Writes

Understand where uv will write before running:

- `uv sync` and project-aware `uv run` can update both `uv.lock` and the project
  environment (usually `.venv`). Use `uv run --no-project` for standalone helpers.
- `uv lock` writes `uv.lock`.
- `uv add` edits `pyproject.toml` and `uv.lock`.
- `uv python install` writes to `UV_PYTHON_INSTALL_DIR`.

Keep the project as the working directory for project commands. Follow the
[Python uv project workflow](../python-uv-project-workflow/SKILL.md#uv-workflow)
for lockfile and environment policy. Only make changes within the task's scope.

## Preferred Patterns

If a one-off tool is already installed and acceptable for the repository,
prefer it before `uvx` to avoid avoidable downloads. For example, run `zizmor`
directly when present and use `uvx --quiet --no-progress zizmor` only as the
fallback.

For one-off tool execution:

```sh
uvx --quiet --no-progress tool-name ...
```

For a standalone helper with an extra Python dependency:

```sh
uv --quiet --no-progress run --no-project --with pyyaml python path/to/helper.py args...
```

Use `--quiet --no-progress` for pass/fail commands when diagnostics remain visible.
Do not quiet commands whose output is the requested payload, such as `uv tree`.
Use verbose output only when diagnosing a failure or when the user requests it.

## After Running

Report approval, project changes, or temporary uv state when they affect verification,
reproducibility, persistence, or required user action. Do not imply temporary state persists.

If `uvx --quiet --no-progress <tool>` fails with DNS, registry, or
package-download errors, classify
that as environment/tool acquisition failure, not as a finding from the tool
itself. Use an installed binary or retry through the permitted network path described above.
