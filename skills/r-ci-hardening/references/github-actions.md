# Hardened GitHub Actions Patterns for R Packages

## Shared Hardening

Apply `$github-actions-hardening` for action pins, inline version comments,
permissions, checkout credentials, concurrency, pull-request safety,
Dependabot, and the shared workflow audit. This reference covers only the R
package semantics that generic workflow tooling cannot validate.

## R Setup

Replace `<full-sha>` and `<tag>` together in the examples. Use the same
verified release for `r-lib/actions` steps in a workflow when possible.

```yaml
- uses: r-lib/actions/setup-r@<full-sha> # <tag>
  with:
    use-public-rspm: true
- uses: r-lib/actions/setup-r-dependencies@<full-sha> # <tag>
```

## Optional Dependency Coverage

When one `Suggests` package is intentionally unavailable, do not let an ignore
rule hide all optional-path coverage. Use explicitly named jobs with distinct
dependency modes:

- `hard-only` uses `dependencies: '"hard"'` to exercise the package without
  suggested dependencies.
- `available-optional` uses `dependencies: '"all"'`, lists an unavailable
  suggestion as `<package>=?ignore` in `extra-packages`, and sets
  `_R_CHECK_FORCE_SUGGESTS_: false` only where that exception is intentional.

After dependency setup, make the available-optional job fail when any expected
installable suggestion is absent, for example with `requireNamespace()` checks.
Log the ignored package and rationale beside the exception so the reduced
coverage is visible in the job output. `actionlint`, zizmor, and pin audits
validate workflow structure, not hosted dependency resolution; require a
GitHub-hosted run before claiming this matrix is exercised.

When a job requires tests that may skip on ordinary installations, make that job fail
on skipped required cases. For example, set `REQUIRE_NATIVE_TESTS=true` only in the
configured job. If every case in `test-native.R` is required there, use the installed
suite's existing `test_check()` call in `tests/testthat.R` once and inspect its result.

```r
results <- testthat::test_check("mypkg")
if (Sys.getenv("REQUIRE_NATIVE_TESTS") == "true") {
  cases <- as.data.frame(results)
  required <- cases[cases$file == "test-native.R", , drop = FALSE]
  stopifnot(nrow(required) > 0L, !any(required$skipped))
}
```

For mixed files, select the required cases by name and check that each appears.
Withhold one prerequisite to verify that the configured job fails and the ordinary
suite still permits the skip. Restore it and confirm the required cases run.

## External Source Health

For packages that download external datasets or assets, keep endpoint health
monitoring separate from pull-request tests and `R CMD check`. Use a dedicated
read-only workflow with `workflow_dispatch` and a low-frequency schedule.
Scheduled runs should be advisory by default; a manual input may opt into
strict failure when a maintainer wants a hard availability check.

- Probe a curated manifest of canonical download assets instead of scraping
  README, article, or citation links.
- When the manifest repeats package downloader defaults or URL constants, run
  a cheap local preflight before network work. Check required fields, empty or
  malformed values, duplicate asset identities and URLs, and correspondence
  with source-derived expected URLs so the manifest cannot silently become a
  second source of truth.
- Try `HEAD` first, then fall back to a one-byte range GET for servers that do
  not implement `HEAD` reliably. Use short timeouts and no retries by default;
  allow at most one bounded retry when the host warrants it.
- Pin actions, retain read-only permissions, disable persisted checkout
  credentials, and publish an endpoint-status table in the step summary.

Treat unreachable sources as upstream service state, not package-regression
evidence. Validate workflow structure and exercise parser or manifest behavior
without network access; only a live probe can establish current reachability.

## R CMD Check Vignettes

Static workflow checks do not validate the package semantics of
`r-lib/actions/check-r-package` inputs. When a workflow intentionally skips
vignettes, especially PDF vignettes, check both `rcmdcheck` layers:

- `with.args` passes arguments to `R CMD check`.
- `with.build_args` passes arguments to `R CMD build`.

If the policy is "do not build vignettes" and no `inst/doc` output is expected,
use this shape:

```yaml
- uses: r-lib/actions/check-r-package@<full-sha> # <tag>
  with:
    args: 'c("--no-manual", "--ignore-vignettes")'
    build_args: 'c("--no-manual", "--no-build-vignettes")'
```

When diagnosing failures, reproduce the action inputs locally. Inspect the raw output and
[confirm completion](../../r-package-workflow/references/checks.md#final-validation-bundles)
before relying on the diagnostic counts.

```sh
Rscript -e '
check <- rcmdcheck::rcmdcheck(
  args = c("--no-manual", "--ignore-vignettes"),
  build_args = c("--no-manual", "--no-build-vignettes"),
  error_on = "never"
)
print(check)
if (!isTRUE(check$status == 0L)) stop("R CMD check did not complete successfully", call. = FALSE)
'
```

Treat `--no-build-vignettes` in `args` without matching `build_args` as
suspicious: it can leave `R CMD build` free to rebuild vignettes while
`actionlint`, `zizmor`, and action-pin audits still pass.

## Manual R-hub Diagnostics

Static workflow validation does not establish that sanitizer, Valgrind, or
recent-compiler diagnostics actually ran. Before dispatching a manual R-hub
matrix, verify authenticated access without exposing credential values and,
when the workflow requires them, confirm the expected environment and secret
names are configured. Confirm that the dispatch branch contains both the
intended commit and the intended workflow definition.

Dispatch explicit platform inputs and capture the exact resulting run identity;
do not infer it later from whichever run happens to be newest. Wait for every
dynamically resolved platform job, including post-job steps, to reach a terminal
state. Setup success or the first green job is not matrix completion.

For each resolved job, retain the platform or job name, URL, conclusion,
timestamps or runtime, and package-check summary. Inspect both annotations and
logs even when the run is green: annotations may omit package notes, diagnostic
summaries, or nonfatal infrastructure messages.

If `gh run view --log --job` is waiting for the run and finished-job details are
useful now, use the job ID from the intended attempt with
`gh api repos/OWNER/REPO/actions/jobs/JOB_ID/logs`. If the CLI rejects escape
sequences, use `--allow-escape-sequences` with output redirected to a file and
sanitize excerpts before displaying them. Continue monitoring the remaining jobs.

Classify findings as package behavior, dependency behavior, or R-hub/CI
infrastructure. Preserve package warnings and notes in the acceptance summary;
do not turn a cache race or other post-job service message into a package
failure. After a package fix, rerun the affected diagnostics and re-establish
terminal evidence instead of relying on the earlier matrix.

When sanitizer or linker diagnostics implicate compiled dependencies, compare restored cache keys
and the jobs' compiler, C++ runtime, and BLAS/LAPACK configuration. If incompatible jobs restored
the same cache, rerun the affected checks with cold caches scoped to compatible toolchains and
native libraries. Keep dependency selection and package-check scope the same.

## Pkgdown

After scaffolding, restore hardening while preserving the configured publishing backend and output
destination. Confirm publishing state through `$r-docs-pkgdown`; workflow audits do not prove remote
Pages or homepage configuration. Keep builds read-only and deployment permissions backend-specific.

This branch-publication example uses `docs` and `gh-pages`; adapt both to repository configuration.
For an existing Pages artifact workflow, retain `actions/deploy-pages` with narrowly scoped
`pages: write` and `id-token: write` deployment permissions.

Scope hidden-file inclusion to generated site output. Verify that required `.nojekyll` files survive
the upload/download handoff, including development output when present.

```yaml
name: pkgdown

permissions:
  contents: read

concurrency:
  group: pkgdown-${{ github.event_name != 'pull_request' || github.run_id }}

jobs:
  build-site:
    runs-on: ubuntu-latest
    env:
      GITHUB_PAT: ${{ secrets.GITHUB_TOKEN }}
    steps:
      - uses: actions/checkout@<full-sha> # <tag>
        with:
          persist-credentials: false
      - uses: r-lib/actions/setup-pandoc@<full-sha> # <tag>
      - uses: r-lib/actions/setup-r@<full-sha> # <tag>
        with:
          use-public-rspm: true
      - uses: r-lib/actions/setup-r-dependencies@<full-sha> # <tag>
        with:
          extra-packages: any::pkgdown, local::.
          needs: website
      - name: Build site
        run: Rscript -e 'pkgdown::build_site_github_pages(new_process = FALSE, install = FALSE)'
      - name: Upload site artifact
        if: github.event_name != 'pull_request'
        uses: actions/upload-artifact@<full-sha> # <tag>
        with:
          name: pkgdown-site
          path: docs
          include-hidden-files: true
          if-no-files-found: error

  deploy-site:
    if: github.event_name != 'pull_request'
    needs: build-site
    runs-on: ubuntu-latest
    permissions:
      contents: write # zizmor: ignore[undocumented-permissions] required to publish docs
    steps:
      - uses: actions/checkout@<full-sha> # <tag>
        with:
          persist-credentials: false
      - uses: actions/download-artifact@<full-sha> # <tag>
        with:
          name: pkgdown-site
          path: docs
      - uses: JamesIves/github-pages-deploy-action@<full-sha> # <tag>
        with:
          clean: false
          branch: gh-pages
          folder: docs
```

## Coverage

Treat coverage measurement, report generation, external upload, and badge
display as separate outcomes. A green job proves publication only when the
uploader itself succeeded; direct `covr::codecov()` calls may return a rejected
HTTP response without failing the R step. When a badge disagrees with a recent
job, inspect the job's computed package coverage and terminal upload diagnostic,
then use a local `covr` line map for gap triage while allowing for platform and
compiler instrumentation differences.
When `codecov.yml` filters define a source-ownership boundary, validate the exact file with Codecov's official validator, inspect the normalized filter rather than syntax acceptance alone, and after upload confirm the hosted processed file list or totals exclude the intended paths.

Generate and print coverage on pull requests, including those from branches
in the same repository. For token-authenticated Codecov uploads, restrict the
workflow's push trigger to trusted branches and run the upload only on those
pushes. Keep the token on the upload step and fail on rejection. Install both
`covr` and `xml2` because `covr::to_cobertura()` loads `xml2` directly.

```yaml
- uses: r-lib/actions/setup-r-dependencies@<full-sha> # <tag>
  with:
    extra-packages: |
      any::covr
      any::xml2
      local::.
    needs: coverage
- name: Generate coverage report
  run: Rscript -e 'cov <- covr::package_coverage(type = "tests"); print(cov); covr::to_cobertura(cov, filename = "cobertura.xml")'
- name: Upload coverage report
  if: github.event_name == 'push' && github.actor != 'dependabot[bot]'
  uses: codecov/codecov-action@<full-sha> # <tag>
  with:
    token: ${{ secrets.CODECOV_TOKEN }}
    files: ./cobertura.xml
    fail_ci_if_error: true
```

Check that PRs and Dependabot runs still generate reports but skip the
authenticated upload. On a trusted push, verify that the upload succeeded.
Tokenless public upload may remain a deliberate policy when its observed
reliability and failure signaling are acceptable. Add `.covrignore` only for
intentional exclusions.

## Dependabot

Dependabot policy is owned by `$github-actions-hardening`; use its
[Dependabot guidance](../../github-actions-hardening/SKILL.md#dependabot) rather
than maintaining an R-specific copy here.
