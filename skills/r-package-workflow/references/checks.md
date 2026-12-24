# R Package Check Selection

Use the smallest check set that exercises the changed contract, plus explicit
repository gates. Broaden when touching shared behavior, generated files,
infrastructure, or compiled code. A scoped prose correction normally needs
source, link, and relevant render checks; it does not itself require full
package tests. A passing check on unchanged inputs need not be repeated unless
new changes, failures, or unresolved concerns invalidate that evidence.

## R Behavior

Use the package's configured test runner; the focused and full-test examples below assume testthat.

- Focused test file: `Rscript -e 'testthat::test_local(filter = "pattern")'`
- Focused package-style test file:
  `Rscript -e 'pkgload::load_all(); testthat::test_file("tests/testthat/test-name.R")'`
- Full tests: `Rscript -e 'testthat::test_local()'`
- Full package check: `Rscript -e 'check <- devtools::check(document = FALSE, args = c("--no-manual"), error_on = "note"); if (!isTRUE(check$status == 0L)) stop("R CMD check did not complete successfully", call. = FALSE)'`

Before running a single `tests/testthat/test-*.R` file directly, inspect
`tests/testthat.R`. If the suite loads the package before running tests, use
`pkgload::load_all()` before `testthat::test_file()`. A bare `test_file()`
failure such as "could not find function" may be a harness failure, not package
behavior, when no package code was loaded.

Run full tests after changes to exported behavior, validation, data conversion,
cross-module helpers, or test fixtures used by multiple files.

## Stochastic And Threaded Reproducibility

When reviewing or documenting an exported stochastic or approximate operation,
identify which layer owns the seed and exercise a bounded matrix:

- repeat the same seed with the same thread count;
- change the seed while holding other inputs fixed;
- repeat at one thread and at a supported multi-thread count; and
- exercise a precomputed or saved-intermediate route when one exists.

Compare the user-relevant result with the exactness or tolerance appropriate to
its contract. Document the backend and the precise seed and thread conditions
under which reproducibility was observed; do not generalize one environment's
result into an unconditional cross-platform guarantee. When threaded execution
is nondeterministic, give users a deterministic execution mode or a persisted
intermediate strategy when durable reproduction matters.

When a locally seeded operation promises to preserve the caller's RNG stream, compare actual next
draws with a no-call control under each supported generator, not only `RNGkind()` and `.Random.seed`.
[R's RNG documentation](https://stat.ethz.ch/R-manual/R-devel/library/base/html/Random.html)
notes that `.Random.seed` omits Box-Muller cached state and may not capture other generators' state.
Qualify isolation claims accordingly. An explicitly supported Inversion normal generator can avoid
that Box-Muller limitation; do not silently change the caller's generator to satisfy the test.

## Dependency Attachment Changes

When moving a runtime dependency from `Depends` to `Imports`, validate the
installed search-path contract in a fresh library and a separate
`Rscript --vanilla` process. Check attachment, namespace loading,
package-internal calls, qualified method dispatch, and representative
unqualified user calls as distinct surfaces. Do not use `load_all()` or a
development session where the dependency may already be attached as evidence.

For returned `Matrix` S4 objects, obtain an object from the installed package,
assert that `package:Matrix` is absent from `search()` while its namespace is
loaded, and exercise display, group operations, multiplication, subsetting,
conversion, and Matrix-qualified generics such as `Matrix::t()` or
`Matrix::rowSums()`. An unqualified base generic can select a default method
when Matrix is not attached even though registered Matrix behavior remains
healthy; decide explicitly whether that user-visible change is intended.

## Reference Metadata Applicability

When a scientific factory returns stored reference metadata or its accepted
dimension/configuration domain changes:

1. Search executable consumers before adding, removing, or normalizing fields.
2. Inventory value and location fields such as `fmin` and `xmin` separately.
   Distinguish the factory's accepted domain, a formula's mathematical scope,
   and the configuration represented by each stored literal.
3. Test the smallest valid and exceptional boundary classes plus the stored
   reference configuration through the relevant callbacks. A passing stored
   example does not establish an all-dimensions or all-configurations claim.
4. Check that metadata and documentation state field applicability accurately,
   including empty-index or degenerate branches admitted by a widened contract.
5. When an adapter exposes applicability, represent documented applicability,
   known inapplicability, and an unestablished rule separately. In R, use
   `TRUE`, `FALSE`, and `NA` respectively, and retain a compact evidence-basis
   field such as fixed configuration, documented dimension rule, mismatch,
   missing reference, or unencoded rule. Compatible vector length proves shape,
   not reference validity.

For baseline or no-change validation, treat `devtools::run_examples()` as a
potentially mutating command. Check `git status` immediately afterward and
record or revert unrelated metadata churn, especially roxygen maintenance in
`DESCRIPTION` such as `Config/roxygen2/version` changes. When examples need to
be exercised without documentation upkeep, prefer
`devtools::check(document = FALSE, ...)` when it gives enough coverage.

## Focused Documentation And Compiled Checks

Use `$r-docs-pkgdown` for roxygen, README, article, vignette, and pkgdown
validation. Its routed
[documentation-validation reference](../../r-docs-pkgdown/references/validation.md)
owns fresh-session checks and the restricted temporary-library install recipe.

When CI intentionally skips vignette building, use the two-layer `rcmdcheck`
contract in `$r-ci-hardening`; workflow build and check arguments have different
owners. Use `$r-rcpp-package` for attribute regeneration, generated-wrapper
review, compiled checks, and C++ formatting boundaries.

## R Warning Attribution

When a warning mentions symbols that could be local code, graphics/device state,
or dependency internals, prove the source before assigning blame:

1. Reproduce a minimal path and the user's full path.
2. Search local package code first for the warning text, symbol, helper name, or
   call path.
3. If the signal points into a dependency, inspect exported and unexported
   helpers:
   `getAnywhere("name")`, then
   `get("name", envir = asNamespace("pkg"), inherits = FALSE)` when the package
   is known.
4. Use `options(warn = 2)` or focused tracing only when needed to turn an
   intermittent warning into a traceback.
5. Do not attribute the warning to platform graphics, headless devices, or local
   plotting code until both the local path and dependency path have been checked.

Record the exact warning text, local call path, dependency package/helper, and
line or expression that emits the warning.

## Final Validation Bundles

Git ignore rules do not exclude files from `R CMD build`. Before building from a checkout,
check whether package exclusions cover private working files, including ignored files.
For a linked worktree, exclude the `.git` pointer with an anchored `.Rbuildignore` entry
such as `^\.git$`.

If private files could enter the archive, build from a clean copy of the intended source.
When exporting a commit with `git archive`, include any intended uncommitted edits separately
in the copy. Inspect the tarball contents before installation, checks or sharing.

For release-like checks or package-wide work on cleanup, infrastructure, or documentation, run full
tests, a package check, and configured formatting/lint gates. The commands below illustrate the
testthat/Air/lintr profile; use repository equivalents for other tooling.
Require 0 errors, 0 warnings, and 0 repository-attributable notes before claiming
a clean package check. A known baseline establishes attribution; it does not
make a failing gate pass. Repair failures within the accepted scope and report
unrelated diagnostics and their effect on completion:

- full tests: `Rscript -e 'testthat::test_local()'`
- package check:
  `Rscript -e 'check <- devtools::check(document = FALSE, args = c("--no-manual"), error_on = "note"); if (!isTRUE(check$status == 0L)) stop("R CMD check did not complete successfully", call. = FALSE)'`
- formatting: `air format . --check`
- Run lint using the configured invocation or the fallback in [Formatting and Lint](#formatting-and-lint).
- complete [workflow audit](../../github-actions-hardening/SKILL.md#checks) from
  `$github-actions-hardening` when workflows changed;
- pkgdown build when site output, articles, examples, or `_pkgdown.yml` changed.

Before accepting diagnostic counts, confirm successful process completion from
the returned check `status` and raw output. A halted `rcmdcheck` or
`devtools::check()` run can report 0 errors, warnings, and notes even with
`error_on = "note"`. Treat a nonzero status or an incomplete log as failed or
incomplete validation; use the network rerun below when blocked metadata access
caused the halt.

When preparing a CRAN candidate, follow the routed
[release lifecycle](release.md) after development checks. It owns candidate
identity, release validation, submission, acceptance, and return to development.

For substantive ordinary handoffs of roxygen-managed packages, compare recorded and installed
generator versions and probe synchronization even when comments and signatures are unchanged. Follow
the [roxygen synchronization recipe](../../r-docs-pkgdown/references/pkgdown.md#roxygen) when drift is
reported; a clean check with generation disabled does not establish generator synchronization. Reuse
an already completed probe and generation on the same final candidate.

Inspect generated and temporary output before finalizing:

1. From the package root, run
   `${HOME}/.agents/skills/r-package-workflow/scripts/audit-generated-r-files.sh`
   when the installed skill is available.
2. If the helper is unavailable, run the same check from the package root.

   ```sh
   git status --short --untracked-files=all -- \
     R/RcppExports.R src/RcppExports.cpp \
     R/cpp11.R src/cpp11.cpp \
     NAMESPACE 'man/*.Rd' docs
   ```

   Check whether `docs/` exists or is tracked, and review the reported changes.
3. Run `git diff --check`.
4. Confirm no local `*.Rcheck`, temporary pkgdown destination, or other build
   artifact remains in the repo.

`git diff --check` does not cover files that are still untracked. After
creating new files, run an explicit whitespace check over those paths, such as
`rg -n '[ \t]+$' <new-files>`, or use
`git diff --no-index --check /dev/null <new-file>` for a single file.

## Restricted Environment Mechanics

Apply the diagnostic-ownership rule in `SKILL.md` before interpreting sandbox,
CI-container, or external-service output. Preserve these exact recipes:

- When R tooling needs caches in a restricted filesystem, redirect them to a
  writable temporary path such as `XDG_CACHE_HOME=/tmp/r-cache`.
- Before a one-off reticulate probe, honor the project's Python selection. When
  an existing interpreter is suitable, check required imports with that
  executable and set `RETICULATE_PYTHON` for a fresh R process before Python
  initializes. For example, with `project_python` set to the project-selected
  existing interpreter, check NumPy:

  ```sh
  probe_python="$("$project_python" -c 'import sys, numpy; print(sys.executable)')" &&
    RETICULATE_PYTHON="$probe_python" \
      Rscript --vanilla -e 'stopifnot(reticulate::py_module_available("numpy"))'
  ```

  If the project requires a managed environment, follow `$uv-sandbox-workflow`
  for writable caches and acquisition while preserving that environment choice.
- When material pkgdown or package-check validation fails because DNS, CRAN
  metadata, or external assets are blocked, rerun through the applicable
  network-approval path before assigning the failure to package behavior.
  If the interruption left a partially initialized site, follow the
  [pkgdown build notes](../../r-docs-pkgdown/references/pkgdown.md#build-notes)
  before retrying.
- When an otherwise clean check reports that it cannot verify current time, or
  a bad-clock NOTE has been attributed to a stale external time source using
  the clock witnesses in the casebook, rerun only that check with remote clock
  verification disabled:

  ```r
  check <- withr::with_envvar(
    c("_R_CHECK_SYSTEM_CLOCK_" = "FALSE"),
    devtools::check(document = FALSE, args = c("--no-manual"), error_on = "note")
  )
  if (!isTRUE(check$status == 0L)) {
    stop("R CMD check did not complete successfully", call. = FALSE)
  }
  ```

  Retain every other check setting, disclose the initial diagnostic and clean
  rerun, and continue to fail genuine future-timestamp findings.

If ownership remains ambiguous after the relevant rerun and attribution
checks, consult the optional
[check diagnostic cases](check-diagnostic-cases.md). The casebook distinguishes
observation boundaries; it is not an additional default checklist.

## Formatting and Lint

- Air owns supported R formatting: `air format . --check`.
- Lintr should complement Air. Use the repository's configured lint invocation and pinned version
  when available. The invocation may load the development environment needed to resolve test
  helpers even when a fresh package install resolves package symbols. Without a configured
  invocation, use the fallback command below.
  `Rscript -e 'lints <- lintr::lint_package(); print(lints); quit(status = if (length(lints) > 0) 1L else 0L)'`

Preserve explicit repository or user opt-outs; changing them needs authority. CI gates should run
on relevant push and pull-request changes and fail on findings. Verify a new or repaired gate with
a deliberately failing fixture, then observe the actual hosted step and installed tool version for
the published commit. Workflow existence and local success alone do not establish hosted execution.

For coordinated local-tool and multi-repository CI upgrades, use the source repository's
[weekly R tooling maintenance prompt](https://github.com/jlmelville/codex-workflows/blob/main/prompts/weekly-r-tooling-updates.md).
Its settings and upgrade authority are separate from routine package work.

A clean directory check does not prove embedded R in Markdown or Quarto was
formatted. Use a supported cell or injected-language integration, or an
exercised helper that extracts and reinserts only R block bodies. Do not pass a
whole Markdown document to Air and call its parse failure a format result.

Before attributing a local failure to CI, compare the revision, tracked inputs, tool versions,
configuration and invocation with the hosted step. Classify local-only files separately.

When Air CI fails, inspect the workflow and config, compare local and pinned
versions, then run `air format .` and `air format . --check` and report the diff
scope. Treat a version mismatch as an upgrade decision: trial the newer version
on a temporary copy; if its diff is accepted, update the explicit CI pin and
local tool together, otherwise use the pinned version and report the mismatch.

When establishing local/CI lint parity, compare lintr versions as well as configuration and
invocation; identical commands can exercise different rule defaults across releases. Reproduce a
mismatch with the CI version before changing policy. When witnessed drift or duplicated commands
justifies it, use one project entry point that checks the required version and gives an actionable
installation diagnostic, with CI installing that same version.

For scoped work, format and check the intended paths before the repository-wide
check. Review unexpected non-generated `R/` changes on a temporary copy. Exclude
generated bindings, `NAMESPACE`, `man/*.Rd`, and pkgdown output unless their
generator is intentionally running.

When changing `.lintr` policy in an Air-formatted repo, trial candidate linters
without editing the config first. During discovery, isolate the trial from
inherited user or local config by using explicit linters and
`parse_settings = FALSE`:

```sh
Rscript -e 'linters <- lintr::linters_with_defaults(line_length_linter = NULL, object_usage_linter = NULL); lints <- lintr::lint_package(linters = linters, parse_settings = FALSE); print(lints); quit(status = if (length(lints) > 0) 1L else 0L)'
```

Enable only rules that stay low-noise on the real package. Treat
`object_usage_linter` and `line_length_linter` as high-risk in same-package
work until proven otherwise.

When `object_usage_linter` flags ordinary functions defined elsewhere in the
same package, load the current source in that process or install it into a
temporary first library before adding suppressions. Reserve
`utils::globalVariables()` for genuine NSE or data-mask symbols.

After editing `.lintr`, rerun `air format . --check` and the lint invocation with the saved config
and normal settings parsing.
Keep multi-line `.lintr` continuations indented as valid DCF. Use `# fmt: skip`
only for shape-sensitive fixtures where Air reduces readability.
