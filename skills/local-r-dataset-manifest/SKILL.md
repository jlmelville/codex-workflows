---
name: local-r-dataset-manifest
description: Choose R benchmark datasets and components that fit the workload and available memory. Validate and load local or shared datasets and saved nearest-neighbor graphs.
---

# Local R Dataset Manifest

## Find The Collection

Find `knowledge_root` and `r_datasets` in
`${XDG_CONFIG_HOME:-$HOME/.config}/codex-workflows/resources.json`.

Before recommending or choosing local or shared benchmark datasets or components,
read the memory guidance in `datasets/r-benchmarks.md` under `knowledge_root`.
Use the guidance for the machine running the benchmark. If the guide is unavailable
or doesn't cover that machine and dataset version, estimate memory from catalog
`object_bytes` or manifest dimensions and state the uncertainty. Account for working
copies, dense intermediates and concurrent runs. Choose only the components the
experiment needs.

Honor an explicit source. Otherwise prefer the local
`manifest` for local data. Use the shared catalog below when `remote` is configured
and the task needs shared data or a bundle unavailable locally. Report missing
configured files. Never guess a drive or silently substitute a same-named dataset.

Also consult the guide for graph reuse, provenance or loading conventions when available.
Check the current manifest notes and relevant definitions in `r_datasets.helpers`
before relying on a local helper. Inspect only the functions needed.
Keep private paths and notes out of Git.

When neither collection provides the needed data, check
known R-native dataset packages and relevant sibling repositories for a
canonical structured loader before parsing raw artifacts or adding a bridge.
Validate split and metadata fields, provider version or commit, acquisition URL,
and stable digests; use raw files or a foreign-language loader only as fallback.

## Shared Catalog

Use only a trusted private source. Read the catalog before fetching a bundle.

```sh
Rscript --vanilla -e 'source(commandArgs(TRUE)[1]); print(benchmarks$load())' \
  "${HOME}/.agents/skills/local-r-dataset-manifest/scripts/benchmarks.R"
```

A catalog row describes one file. Match source digest and dimensions. Budget `bytes` on
disk and `object_bytes` in R plus analysis memory. Use `benchmarks$load(name, "graph")` for
`Y` and `nn`, `benchmarks$load(name, "X")` for the feature matrix, or `benchmarks$load(name)`
for both parts. Graph dimensions describe the source X. Verify graph conventions against
`source_sha256`. Keep partial data out of the local manifest.

Refresh stale metadata with `benchmarks$load(refresh = TRUE)`. Report persistent checksum
failures. Keep downloads outside benchmark timing. On the source host, `benchmarks$publish()`
lists datasets missing either file. With authorization, `benchmarks$publish(names_to_share)`
publishes full pairs or restores missing parts. Reserve `replace = TRUE` for an authorized
correction or upgrade from a graph-only export. The upgrade replaces the graph file and can
share additional metadata. Check sync completion. Keep settings, credentials and manifests private.

## Manifest Contract

Each manifest row names a curated bundle:

- `file` is unique across the manifest and maps to `path` basename `<file>l.Rda`.
- The `.Rda` loads exactly one object named `<file>`.
- The object is a list with `X`, `Y`, and `nn`.
- `X` is a matrix; never record or enumerate `colnames(X)`.
- `nn$idx` and `nn$dist` are both `nrow(X) x 150`.
- `nn_k` is `150`, and neighbor row counts match `nrow(X)`.

Before reusing a graph, establish its metric, index base, self inclusion and
row order from evidence for this bundle. Shape alone cannot establish those
facts. Exclude self by row identity when counting other neighbors. If notes
are unavailable, verify the needed facts directly or report the uncertainty.

Treat broad inventories of every `.Rda`/`.Rds` file as discovery aids only. The
manifest is the curated source of truth for agents choosing benchmark data.

## Derived Feature Caches

For reusable unsupervised features, fit the declared transform on the full source and cache its scores before deterministic
benchmark row selection. Record source and cache digests, transform settings and order, seed, and dependency version;
validate one finite, dimensioned object in isolation. Keep an incomplete bundle out of the manifest, and fit on training
rows when evaluation roles make full-data fitting leakage.

## Local Manifest Updates

The validator uses Python 3 for settings. An explicit `--manifest PATH` needs
only base R. Full validation opens every local file.

1. Validate all rows before changing the live manifest. Choose a private
   temporary draft outside Git that will survive the R session.

   ```sh
   draft=$(mktemp "${TMPDIR:-/tmp}/manifest.XXXXXX")
   Rscript --vanilla "${HOME}/.agents/skills/local-r-dataset-manifest/scripts/validate_manifest.R" --draft "$draft"
   ```

2. Review the draft and failure report. Use the same manifest for both commands.
   The validator preserves additional columns in place and rejects duplicate column names.
3. Replace the live manifest only after zero validation errors and authorization.
   Request sandbox approval for `--replace` when needed. Replacement revalidates all rows and
   checks the staged file before atomic publication. Empty manifests, `--max-rows` and
   `--draft /dev/null` are rejected for replacement.

   ```sh
   Rscript --vanilla "${HOME}/.agents/skills/local-r-dataset-manifest/scripts/validate_manifest.R" --replace
   ```

Load data in isolated R environments, never `.GlobalEnv`. If validation reports
missing files or structure mismatches, preserve the current manifest and report
all failures.
