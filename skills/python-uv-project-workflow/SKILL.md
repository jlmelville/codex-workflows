---
name: python-uv-project-workflow
description: Develop and validate uv-managed Python projects, including dependency and lockfile changes. Use uv-sandbox-workflow for sandbox execution setup.
---

# Python uv Project Workflow

Use this as the default operating procedure for Python repositories managed by
`uv`. This skill covers project workflow; use `$uv-sandbox-workflow` for Codex
sandbox cache directories, network approval, and `uv run --with` mechanics.

## First Pass

Read applicable repository instructions and inspect the worktree before editing.
Use `pyproject.toml` to resolve package layout, dependencies, and test/lint tools
when needed. Read relevant `uv.lock` entries for dependency or environment
questions; follow affected source, tests, README, and active plans only as the
task requires. Preserve unrelated user edits and work with any overlapping
changes.

## Change Discipline

- Keep behavior fixes, broad formatting, dependency changes, and generated
  artifacts in separate phases unless the user requests a combined sweep.
- For API, component boundary, or operator workflow design changes, use the
  [consumer-task sketch](../planning-workflow/SKILL.md#first-decisions) before
  settling the interface. This does not require a persistent plan.
- Keep comments and documentation about durable contracts or tradeoffs, not
  prompts, conversations, agents, temporary plans, or implementation history.
- When large arrays or sparse data are involved, inspect allocation and storage
  behavior before accepting transformations on hot paths.

## uv Workflow

When projects need separate environments, check inherited `UV_PROJECT_ENVIRONMENT`
and `UV_PYTHON` before installation and child launch. Even with `VIRTUAL_ENV` unset,
an absolute environment path can send several projects to one location. A host
interpreter override can replace a child's environment in place. Clear unintended
overrides only for affected commands. Check each child's Python version and
`sys.prefix` against its project settings. Preserve intentional sharing.

After changing a local dependency installed as a non-editable copy, compare the
module each affected runner imports with the intended source and exercise the
changed behavior. Lock and compatibility checks can pass with stale copies.
Reinstall the affected package where needed and repeat the check.

An exact sync can remove manually installed packages even with `--locked`.
If the project relies on them, preview the intended options with
`uv sync --locked --dry-run`. If it proposes removing a required package,
preview again with `--inexact` and check for conflicts before proceeding.
After the refresh, check dependency compatibility and exercise the affected operation.

Prefer project-managed commands:

```sh
uv --quiet --no-progress sync --locked
uv --quiet --no-progress run --locked pytest -q
uv --quiet --no-progress run --locked pytest -q tests/<area>
uv --quiet --no-progress run --locked ruff format --quiet <paths>
uv --quiet --no-progress run --locked ruff check --quiet <paths>
```

Before changing dependencies, inspect dependency groups and lock policy in
`pyproject.toml`. Use `--locked` for behavior-only setup and validation so a
command fails instead of rewriting `uv.lock`. Reserve unlocked `uv sync`,
`uv lock`, and `uv add` for intended dependency changes. Do not edit `uv.lock`
manually.

For CI interpreter selection, package-manager migration, nested workspaces,
resolver policy, lock metadata, or invalid dependency metadata warnings, read
[dependency-resolution.md](references/dependency-resolution.md). For advisory
checks, missing updates or recurring dependency proposals, see
[update automation](references/dependency-resolution.md#update-automation).

When using uv in Codex, follow `$uv-sandbox-workflow` for writable state and active network policy.
Preserve configured writable caches; use temporary overrides and approval only when needed.

When a comparison depends on native compiler or flag changes, check which extension a
fresh process loads, compare the binaries and exercise the affected behavior. Even a
successful build report can hide reused objects. If reuse is in doubt, repeat with the
same lock, a fresh build directory and an isolated uv cache for each configuration.

## Tests And Validation

Use [Python test hygiene](../python-test-hygiene/SKILL.md) for numerical contracts,
stateful workflows and regression design. For type checking, resolve the project's
interpreter and import roots first. Reproduce a consequential diagnostic, distinguish
library typing gaps from runtime defects, and start enforcement at a meaningful
boundary that already passes. Avoid broad suppressions to make a first run green.

Choose validation based on blast radius:

- Focused unit test for one module or bug:
  `uv --quiet --no-progress run --locked pytest -q tests/test_<area>.py`.
- Public behavior or integration change:
  run the focused test plus the nearest integration test.
- Formatting-only Python change:
  `uv --quiet --no-progress run --locked ruff format --quiet <paths>` and
  `uv --quiet --no-progress run --locked ruff check --quiet <paths>`.
- API, dependency, or broad package change:
  run focused tests first, then
  `uv --quiet --no-progress run --locked pytest -q` when feasible; omit
  `--locked` only when an intended dependency change requires lock resolution.

Before pushing, run the repository's fast CI checks that cover the changed files. Check whether
the type checker includes tests and scripts. In a scratch checkout, include the roots used by
the CI command and verify where imports resolve.

When auditing Ruff config, check whether `select` is replacing Ruff's default
rules. Use `extend-select` for additive choices such as import sorting, or make
the default safety set explicit with rules such as `E4`, `E7`, `E9`, `F`, and
`I`. Decide notebook lint policy explicitly before treating exploratory notebook
findings like package source or test failures.

For behavior changes, state what failed or was missing before and what now
passes or works after. If a command is expensive, optional-data-dependent, or
unavailable, report that honestly and name the command that should be run.

When verification uncovers non-obvious operating knowledge worth reusing, or a
change or observed drift affects an existing verification recipe, use
`$agent-instructions-maintenance`.

For resumable or checkpointed runners, or promised process-death or cleanup recovery, use the shared
[persistence and recovery cases](../planning-workflow/references/acceptance-evidence.md#persistence-and-recovery).

For Python CLIs that accept arbitrary numeric vectors, or for cross-language
objective, gradient, Hessian, or autograd comparisons, read
[numerical-validation.md](references/numerical-validation.md).

## Notebooks And Artifacts

Use `$notebook-inspection` for `.ipynb` files, notebook examples, and their
generated plots or stored outputs. Treat notebooks as examples and
exploratory records, not the primary implementation surface, unless the user is
specifically working on the notebook.

Avoid committing large regenerated outputs unless requested. Generated artifacts
should record the command, data source, random seed, and important parameters
when practical.

Prefer fixtures or small synthetic data for tests. If a Python task depends on
external data, make the missing-data behavior explicit instead of assuming the
file exists on every machine.

## Review Checklist

Before finalizing a substantial diff, check:

- The diff solves the requested problem without unrelated cleanup.
- Compatibility breaks are intentional and reflected in tests or examples.
- Edge cases are handled for empty, tiny, large, sparse, or unexpected
  dtype/shape inputs where relevant.
- Random seeds, ordering assumptions, and counts are explicit where they matter.
- The validation command actually exercises the changed behavior.
- Residual risks and skipped validation are reported plainly.
