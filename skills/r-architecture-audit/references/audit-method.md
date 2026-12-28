# R Architecture Audit Method

Use this reference for R mapper evidence, snapshot compatibility, and R-specific consumer checks.
The shared [architecture-audit](../../architecture-audit/SKILL.md) owns structural judgment and the
report contract.

## Read The Structural Map

The mapper recognizes conventional top-level assignments in `R/`, obtains
function-aware global references with `codetools` when available, and also
retains references where an internal function is passed as a value. It derives
roots from explicit namespace exports, S3 registrations, export patterns, and
package load hooks. Its report contains:

- `functions.tsv`: active top-level functions, source extent, public-root and
  reachability status, complexity, graph degree, component, and test coupling;
- `edges.tsv`: conservative internal function and higher-order references;
- `file-coupling.tsv`: cross-file edges aggregated by source and target file;
- `sccs.tsv`: recursive components, including the files they cross;
- `file-sccs.tsv`: cyclic components of the aggregated file graph, even when every function component
  is a singleton; member sets are radix-sorted, comma-separated paths with `%` and `,` escaped as
  `%25` and `%2C` so filenames remain unambiguous;
- `private-test-coupling.tsv`: direct parsed references from tests to
  non-exported functions. In `result$score`, the field name is literal. In
  `result[[score]]`, the index expression can refer to a private binding.
- `metadata.tsv`: map format, producer and producer version, and reference
  analysis method used for compatibility checks; and
- `diagnostics.tsv`: duplicate definitions and dynamic constructs requiring
  manual review.

Review both extremes: large reachable components may expose responsibility
coupling, while mutually referring unreachable functions may expose an entire
stranded subsystem that a definition-only search misses.

## Inspect Broad Lint Suppressions

Inventory file-wide and large-range lint exclusions and report the files and source lines they hide
relative to the inspected source. Inspect their rationale and sample the hidden diagnostics before
judging removal; suppression extent is a reading priority, not a quality score. For R object-usage
diagnostics, use the [current-package lint context](../../r-package-workflow/references/checks.md#formatting-and-lint)
with current source and relevant test helpers loaded in a fresh process. A stale installed namespace
or a context-free rerun can misclassify ordinary cross-file references as defects.

## Compare Frozen Maps

Keep the [baseline map](../SKILL.md#audit-boundary) unchanged. After cleanup,
map the same package again in the same shell and compare the two snapshots.
The comparator reads `metadata.tsv` and fails closed unless both reports use its
supported map format and producer version and have the same reference-analysis
method. When maintaining the helpers, increment the producer version for a
semantic mapping change and the format version for an incompatible table
contract, keeping the mapper and comparator constants aligned.

```sh
Rscript "${HOME}/.agents/skills/r-architecture-audit/scripts/r-architecture-map.R" \
  --package . --out "${audit_dir:?use the baseline run directory}/current" &&
  Rscript "${HOME}/.agents/skills/r-architecture-audit/scripts/r-architecture-diff.R" \
    --before "$audit_dir/baseline" --after "$audit_dir/current" --out "$audit_dir/diff"
```

The comparison reports aggregate deltas and machine-readable changes in
functions, reachability, complexity, edges, cross-file coupling, strongly
connected components, and direct private-test references. Component identity is
based on its member set rather than the mapper's run-local component number.
File-component additions and removals are reported separately in `file-sccs.tsv`. Current maps use
format version 2 and producer version 3. Regenerate both snapshots with the current mapper when
comparing older reports. Inspect responsibility boundaries before judging whether a file cycle
warrants refactoring.

## Confirm R Reachability Claims

Extend the shared consumer search to package vignettes, generated wrappers, and ignored development
material when relevant. Inspect:

- `get()`, `get0()`, `assign()`, `do.call()`, formula or string dispatch, registries, and
  option-driven lookup;
- S3, S4, R6, native registration, package load hooks, and generated wrappers;
- `Collate` or other source-order behavior and duplicate top-level bindings;
- callbacks passed through lists, environments, closures, or external tools;
  and
- documented or supported private entry points used outside the package.

## Trace R Value Families

For a field, mode, or related evidence family that function reachability cannot
represent, build a reproducible lexical reading set with named patterns:

```sh
trace_dir=$(mktemp -d "${TMPDIR:-/tmp}/r-trace.XXXXXXXX") &&
  Rscript "${HOME}/.agents/skills/r-architecture-audit/scripts/r-value-family-trace.R" \
    --package . \
    --family diagnostics \
    --pattern 'field=diagnostic_mode' \
    --pattern 'mode=trace' \
    --out "$trace_dir/diagnostic-family.tsv"
```

The trace scans conventional source, test, and documentation roots and emits one row per matching
file and line, with all matching pattern names, enclosing top-level R function when available, and
source text. Classify the rows using the shared
[boundary and value tracing method](../../architecture-audit/references/boundary-and-value-tracing.md).
