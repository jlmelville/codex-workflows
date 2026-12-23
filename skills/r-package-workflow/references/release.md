# CRAN Release Lifecycle

Use this after development checks for a CRAN candidate. Follow current [CRAN
Repository Policy](https://cran.r-project.org/web/packages/policies.html) when requirements differ from remembered practice.

## Freeze The Candidate

1. Reconcile the version across `DESCRIPTION`, NEWS, generated files, and
   `cran-comments.md`. Classify old remote findings against their exact archive.
2. For roxygen-managed documentation, assess the exact candidate using the
   [roxygen synchronization recipe](../../r-docs-pkgdown/references/pkgdown.md#roxygen), including
   isolated drift evaluation, generated-surface review, metadata classification, and idempotence.
3. Before a native Windows build that renders R Markdown vignettes, check Pandoc using the same R
   executable and environment as the build. Inspect the selected directory and version with
   `rmarkdown::find_pandoc()`, then call `rmarkdown::pandoc_available()` with the minimum version
   the vignettes require and `error = TRUE`.
4. Build with current R-patched or R-release. Inspect the archive's identity, contents, licenses,
   and documentation.

## Validate The Archive

- Run the final CRAN-style check on the archive. A hosted `--no-manual` lane does
  not establish manual or artifact coverage; record their completion.
- Before that check, probe PDF and HTML manual tools independently. Treat missing styles or obsolete binaries as host prerequisites only when
  package evidence agrees. Prefer a user-writable toolchain when needed, verify discovery, run `R CMD Rd2pdf`, and rerun
  exact; host fixes are platform-specific, not source edits.
- Complete material external checks and `revdepcheck`, using
  [revdepcheck.md](revdepcheck.md) first for sensitive dependency universes.
- Report incomplete remote service state separately. Promptly retain expiring
  status, environment, and material text; keep binaries only for diagnosis.

## Prepare Submission Evidence

Keep `cran-comments.md` to release purpose, completed results, and needed diagnostics. For corrections, name the affected
version, result and flavors, bounded diagnostic, and fix. Keep unrun checks, setup failures, and process detail in the handoff;
it is not new public documentation without user approval.

## Submit And Close

Submit through the current form or supported helper and confirm by email. Do not upload while pending; after correction, update
version and evidence as required and await the prior outcome before resubmitting.

## After Acceptance Checklist

Before backfilling an old release, inspect the workflows at the target revision. Trace tag creation
and release publication separately through their triggers, the revision each job checks out and
where it deploys. If either event could overwrite current documentation with an older site, resolve
that risk before triggering it.

- [ ] Confirm CRAN published the intended version; retain its source identity, tag that exact source, then publish the hosting-platform release and notes.
- [ ] Refresh maintained summaries (README, What's New, changelog, or website), pruning by repository convention.
- [ ] Restore development `DESCRIPTION` and NEWS; where conventional, run
  `usethis::use_version("dev")` and inspect any `src/version.c` change.
- [ ] When authorized, commit and push post-release docs and the development reset; deploy owned docs; monitor CRAN and downstream publication-only failures.

Treat tags, releases, pushes, and deployments as separately authorized external mutations. Use repository evidence to find surfaces and report applicability.
