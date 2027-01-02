---
name: r-rcpp-package
description: Develop or review compiled R package code and Rcpp or cpp11 bindings, including native safety, generated wrappers, and compiled checks.
---

# Compiled R Package Work

Use this for compiled-code changes in R packages.

## Core Rules

- Identify the bridge before editing from `DESCRIPTION` `LinkingTo`, source
  attributes, and generated-file headers. Do not infer Rcpp merely from the
  presence of compiled code.
- Read `src/`, `src/Makevars`, relevant R wrappers, and the binding-specific
  generated files: `R/RcppExports.R` and `src/RcppExports.cpp` for Rcpp, or
  `R/cpp11.R` and `src/cpp11.cpp` for cpp11.
- For C++ edits and reviews, apply the [direct include checks](../cpp-development/SKILL.md)
  to maintained code, including `src/` and `inst/include/`.
- Keep generated C++ separate from clang-format decisions.
- Prefer repository-local helper patterns over new concurrency or distance
  abstractions.
- Preserve exception propagation from worker threads; do not swallow worker
  exceptions.

## Generated Files

For manually registered C routines, inspect the registration table and R callers directly.
For generated bindings, use the generator that owns the changed interface.

- For Rcpp, after changing `// [[Rcpp::export]]` functions or attributes, use
  `Rcpp::compileAttributes()` and inspect `R/RcppExports.R` and
  `src/RcppExports.cpp`. Follow the exact
  [Attribute Workflow](references/rcpp.md#attribute-workflow).
- For cpp11, after changing `[[cpp11::register]]` functions or registered
  signatures, use `cpp11::cpp_register()` and inspect `R/cpp11.R` and
  `src/cpp11.cpp`. A hand-maintained parameter rename can change generated R
  formals and C++ signatures without changing the registered function name.

Run the selected generator twice; the second pass must be idempotent. Do not
run the other bridge's generator or hand-edit generated outputs to repair a
diff. If generated output changes unexpectedly, stop and inspect before
layering on more edits.

## C++ Safety

- Validate inputs at the R boundary when possible.
- Treat registered routines as independently reachable when defining their
  supported callers and native safety boundary; technical reachability alone
  does not make direct calls supported.
- Let R own public semantic validation. Keep native checks needed on supported
  paths for representable conversion, bounded allocation, unchecked access,
  thread setup, or algorithm integrity. Do not duplicate whole-input scans
  solely to harden unsupported private calls unless an independent native
  memory-safety boundary is an explicit requirement.
- C++ helpers should still fail loudly for invalid internal states.
- Avoid test-only exported C++ hooks in release code unless explicitly
  documented.
- Use RAII for thread joining and resource cleanup.
- Keep wrapper-owned shared bookkeeping out of parallel workers and commit it
  after a successful join. Define supported state after partial native mutation
  rather than inferring wrapper invariants from an item count.
- Prefer explicit chunk IDs for per-thread RNG streams.

See [rcpp.md](references/rcpp.md) for check guidance.

## Checks

For C++ changes and reviews, run `clang-tidy` on the hand-maintained code in scope.
For general checks on a changed header, analyze a translation unit that includes it
and enable diagnostics for that header. Use the package's clang-tidy command or
compilation database when available. Otherwise pass its actual C++ standard, defines,
and R and dependency include paths after `--`. If no check set is configured, start
with the Clang analyzer and relevant `bugprone` checks.

Review diagnostics before applying fixes. Trace findings in generated bindings to the maintained
signature, attribute, or implementation when possible. Preserve syntax the binding parser accepts
and the R interface callers use, including argument names and defaults. After changing an exported
signature used by a generator, regenerate the bindings, build, and exercise the affected R call.
For implementation work, fix actionable findings in scope and rerun the affected checks. For
a review, report the findings.
Explain material exceptions, including generator-owned code. Report any files the tool could
not analyze and why.

For native assurance reviews, select conditional lanes using
[Native Verification](references/rcpp.md#native-verification), including explicit leak evidence when
cleanup is part of the acceptance contract.

Use repository test, check, and formatting commands; the examples assume testthat and clang-format.
Run only the matching generation command for changed generator inputs. Skip both for manual registration.

```sh
Rscript -e 'Rcpp::compileAttributes()' # Rcpp
Rscript -e 'cpp11::cpp_register()'     # cpp11
Rscript -e 'testthat::test_local()'
clang-format --dry-run --Werror <hand-maintained-C++-paths>
```

For a full package check, use the completion-guarded command in
[R Behavior](../r-package-workflow/references/checks.md#r-behavior).

Always exclude generated `src/RcppExports.cpp` or `src/cpp11.cpp` from
hand-maintained formatting judgments.
