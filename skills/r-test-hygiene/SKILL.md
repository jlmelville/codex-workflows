---
name: r-test-hygiene
description: Design or review R testthat tests and fixtures, assess coverage value, and migrate test infrastructure. Use when test contracts or suite structure need attention.
---

# R Test Hygiene

Read the reference sections that match the failure under review. For a different case in the
same file, scan its headings first.

## Principles

- Test user-visible behavior through exported APIs where practical.
- Keep internal-helper tests only when they protect a meaningful safety
  invariant that cannot be observed through public paths; document why.
- Before intentionally tightening a validation contract, find tests that
  positively characterize the soon-to-be-invalid behavior and invert them to
  rejection expectations before changing production code. Retain the focused
  pre-fix failure set as evidence that the suite distinguishes the old and new
  contracts.
- For numerical or statistical robustness work, inventory existing tests by
  algorithm family before changing behavior. Separate golden trace/output
  regressions from mathematical invariant or property tests, then list missing
  invariants in the active plan. For this work and numerical CI diagnosis, use the relevant
  numerical contract, such as [error budgets](references/numerical-contracts.md#comparison-semantics-and-error-budgets),
  [equivalent variants](references/numerical-contracts.md#variant-equivalence-invariants),
  [transformed inputs](references/numerical-contracts.md#diagnostics-after-input-transformation)
  or [neighbor ties and cutoffs](references/numerical-contracts.md#bounded-candidate-and-tie-contracts).
- Remove test-only exported R or C++ hooks before release unless explicitly
  justified.
- For cleanup chunks that fix multiple unrelated bugs, organize regression tests
  by bug-scoped files or clearly separated sections so each fix can be reviewed,
  staged, and committed independently.
- Before consolidating test helpers, compare their full bodies, setup, return
  shapes, semantic postprocessing, and call-site contracts. Matching names do
  not prove equivalence, and differently named helpers may be the true
  duplicates; preserve separate raw and normalized fixtures when they protect
  different behavior.
- Keep tests readable enough to explain the behavior under review. Test files
  can use different formatting choices from application code when clarity
  requires it.
- Avoid mixing unrelated fixture reformatting with correctness changes unless
  the user asks for a test-readability sweep.

## Coverage ROI Triage

When an R package already has high coverage, treat `covr` output as a map, not
a target. Use `as.data.frame(covr::package_coverage(type = "tests"))` when you
need inspectable uncovered ranges; direct `$` access on coverage internals can
be brittle. See [function totals](references/coverage-roi.md#function-level-aggregation),
[gaps that line coverage misses](references/coverage-roi.md#coverage-blind-semantic-probes)
or [plot checks](references/coverage-roi.md#visualization-outputs).

Classify gaps by user-visible risk before adding tests. Prefer default public
paths, deterministic internal algebra, and diagnostics users can observe. Do
not invent APIs, exported hooks, or artificial C++ entry points just to cover
defensive-only branches such as overflow guards, dependency failure paths,
builder misuse, or unload cleanup, unless there is a concrete regression or
release risk.

Before writing direct tests for uncovered private helpers, classify each helper
as test, remove, or consciously retain. Use `rg` to confirm active references
in `R/` and `tests/testthat/`; when current public paths no longer use the
helper, prefer removal plus public-contract tests over preserving dead internals
with direct coverage tests.

Before deleting or consolidating tests, identify the still-needed failure each detects and the
surviving test that detects it, or explain why the contract is obsolete. Repair weak assertions when
their contract remains useful. A green remaining suite alone does not establish preserved protection.
When replacement coverage is uncertain, start with the opening
[evidence criteria](../planning-workflow/references/acceptance-evidence.md).

## Refactor Safety Nets

Ask whether a different implementation satisfying the same accepted contract could fail an
assertion. If so, check for unnecessary implementation coupling; language-specific types,
diagnostics and resource limits can still be part of the public contract.

When a fixture could let a plausible mistake pass, use the shared
[acceptance-evidence cases](../planning-workflow/references/acceptance-evidence.md).
For resumable or checkpointed runners, or promised process-death or cleanup recovery, use its
[persistence and recovery cases](../planning-workflow/references/acceptance-evidence.md#persistence-and-recovery).

Before refactoring state machines, hook dispatchers, staged pipelines, caches,
or lifecycle controllers, identify the affected lifecycle invariants. Reuse
tests that distinguish plausible regressions; add focused synthetic tests where
protection is missing. Relevant checks include event order, stage or sub-stage
writeback, termination short-circuiting, validation rollback, eager parameter
propagation, and restart hook replacement. Use named, narrow internal probes
when public golden traces cannot localize those invariants.

Before centralizing or reordering a registry, search tests for parallel
positional expectation vectors. Key content expectations by stable identifiers
and project or join them into current registry order; reserve positional
fixtures for tests where order itself is the public contract.

For [cache validity](references/state-machine-contracts.md#tagged-cache-entries),
[resets](references/state-machine-contracts.md#reset-and-reinitialization) or
[failures and composite transitions](references/state-machine-contracts.md#failure-results-carry-state),
read the matching state contract. The same file covers oracle priority, identity and constructor
wiring.

## Fixture Formatting

For shape-sensitive fixtures, preserve visual structure:

- distance matrices,
- nearest-neighbor index matrices,
- co-ranking matrices,
- triplet matrices,
- expected graph/list structures,
- compact synthetic datasets.

Use `# fmt: skip` immediately before the expression when Air would obscure the shape.
See [matrix fixtures](references/fixtures.md#matrix-fixtures) or
[expected lists](references/fixtures.md#expected-lists).

## Download And Archive Fixtures

For local download or parser fixtures, label-code edge cases, or archive-safety
regressions, read
[download-and-archive-fixtures.md](references/download-and-archive-fixtures.md).

## Diagnostic Regressions

For warning regressions, paired validation branches, metadata attributes, table-driven diagnostic
labels, or nested-process failure output, read
[diagnostic-regressions.md](references/diagnostic-regressions.md).

## testthat Edition Migrations

When opting an existing package into `Config/testthat/edition: 3`, isolate the
migration, record the complete failure set before editing expectations, and do
not assume tolerance semantics are unchanged. See
[testthat-edition-migrations.md](references/testthat-edition-migrations.md).

## Focused Package Tests

Prefer `testthat::test_local(filter = "pattern")` for focused package runs. Reserve direct file
execution for explicit ad hoc probes. Inspect `tests/testthat.R` for package and helper setup
before attributing missing functions to the package. A printed failure alone can leave `Rscript`
with a zero exit status. For a suite that loads the package, use this probe to propagate failures.

```r
pkgload::load_all()
testthat::test_file("tests/testthat/test-name.R", stop_on_failure = TRUE)
```

For [files and contexts](references/test-selection-and-totals.md#focused-file-selection),
[compact totals](references/test-selection-and-totals.md#compact-totals) or
[incomplete runs](references/test-selection-and-totals.md#completeness-review), use the matching check.
When claiming an exact total, name the command and counting convention, reconcile
legacy top-level expectations, and report additional validation lanes separately
rather than folding them into the structured testthat count.

For numerical searches, see [proposal formulas](references/numerical-callbacks-and-results.md#proposal-generation-and-search-liveness)
or [candidate acceptance](references/numerical-callbacks-and-results.md#budgeted-candidate-searches).
Use the same file's sections on callback budgets, result validation or installation of backend
results when those contracts apply.

## Common Commands

Use the public-versus-internal test rule above when the private-call search
finds a candidate. Select commands for the change: use focused tests for scoped
work and the full suite for shared behavior, integration risk, or explicit
repository gates. Include Air or lintr when formatting or lint configuration
changes. For linting, use the repository's configured command so its setup and
file coverage apply. If none is configured, use the
[package lint fallback](../r-package-workflow/references/checks.md#formatting-and-lint).

```sh
rg -n ":::|getFromNamespace|\\.Call|RcppExports|sourceCpp" tests
air format tests/testthat --check
Rscript -e 'testthat::test_local(filter = "pattern")'
Rscript -e 'testthat::test_local()'
```
