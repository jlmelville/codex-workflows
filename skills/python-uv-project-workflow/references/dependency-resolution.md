# uv Dependency Resolution

Use this for CI interpreter selection, package-manager migration, resolver
policy, nested workspaces, dependency metadata, advisories or automated updates.

When changing only a dependency's source, inspect the lockfile diff for changes to the
dependency graph. One package can drop a dependency on another even if all versions match.
If unrelated changes appear, try regenerating with the original uv version when available.
Validate the result with the project's supported uv versions.

## Unexpected Lock Failures

If uv reports a stale lock alongside a configuration parse error, compare the
executable path and `uv --version` in the failing shell and a working shell.
Repeat the lock check with the intended executable before changing the lockfile.

## CI And Package-Manager Migration

Observe the interpreter used by the actual uv validation command; a setup-step
label does not prove that a Python matrix selected the intended runtime. When
changing lock validation, exercise stale project metadata against an unchanged
lock and require failure without repair. `--locked` checks freshness;
`--frozen` skips that check. Follow the current
[CI integration](https://docs.astral.sh/uv/guides/integration/github/) and
[locking semantics](https://docs.astral.sh/uv/concepts/projects/sync/).

Before replacing dependency manifests or package managers, inventory consumers:
scanners, dependency bots, release jobs, caches, and scripts. Update each
affected consumer to the new source or a deliberate compatibility export, then
exercise its entry point. Keep this bounded to actual consumers; a reporting
matrix for every package is unnecessary.

## Nested Workspaces

For multi-workspace repositories or nested uv projects, enumerate every
`pyproject.toml` before changing resolver settings such as `[tool.uv]`
`exclude-newer`. Root settings may not apply when a nested project is run from
its own directory.

After changing resolver settings, run `uv --quiet --no-progress lock` and then
`uv --quiet --no-progress lock --check` in each affected workspace. Lockfile
metadata can change even when package versions do not.

## Invalid Remote Metadata

For uv warnings about invalid dependency metadata or version specifiers,
distinguish the resolved lock state from remote release metadata. The warning
may come from historical releases that were inspected but not selected.

After identifying the package, use
`uv tree --locked --invert --package <name>` to confirm the local reverse
dependency path before recommending local dependency changes.

## Update Automation

When querying GitHub advisories for locked Python packages, check whether the
published name and the normalized lockfile name return different matches for
the same version. Cross-check the inventory against available repository alerts
and trace discrepancies to the affected manifests. If coverage remains uncertain,
report which packages and environments you could verify.

For recurring dependency proposals, compare a merged change, a closed change and
one repeat when available. Read the changed constraints and resolved versions,
then confirm the version imported by the affected job. Distinguish solver failure,
test failure, cancellation, supersession and bot closure. A green run on the old
wheel says nothing about the proposed release.

Check the bot's release-age window against the resolver's cutoff and inspect
which manifests the rule matches. Keep incompatible environments isolated. Prefer
a narrow rule or existing approval queue over disabling updates globally. Verify
the next proposal actually changes the intended distribution. State any closure
cause that the available events cannot establish.

If expected updates are missing, trace a known eligible release through the bot's
lookup for the affected manifest and Python version. Check whether the bot filtered
it out before resolution. When changing a filter, confirm the eligible version
resolves and a known incompatible release stays excluded.

For a Python minor upgrade, separate an unchanged lock check from a compatibility
trial. Use a disposable copy to adjust the interpreter constraints of the host and
its local path dependencies together. Record the smallest dependency refresh
that supplies wheels, run the suite, and exercise a real numerical or plugin path.
Report interpreter, platform, changed packages and untested environments separately.
