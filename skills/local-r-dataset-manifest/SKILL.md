---
name: local-r-dataset-manifest
description: Select, validate and load curated R benchmarks and saved nearest-neighbor graphs from a local manifest or an on-demand shared collection.
---

# Local R Dataset Manifest

## Find The Collection

Honor an explicit source. Otherwise check `r_datasets` in
`${XDG_CONFIG_HOME:-$HOME/.config}/codex-workflows/resources.json`. Prefer the local
`manifest` for local data. Use the shared catalog below when `remote` is configured
and the task needs shared data or a bundle unavailable locally. Report missing
configured files. Never guess a drive or silently substitute a same-named dataset.

For graph reuse, provenance or loading conventions, consult `datasets/r-benchmarks.md`
under the configured `knowledge_root` when available. Check the current manifest
notes and relevant definitions in `r_datasets.helpers` before relying on a local
helper. Inspect only the functions needed. Keep private paths and notes out of Git.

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
lists local names missing a split pair. With authorization, `benchmarks$publish(names_to_share)`
adds whole datasets to the configured local sync folder. Use `replace = TRUE` only for an
intentional correction. Check sync completion. Keep settings, credentials and manifests private.

## Manifest Contract

Each manifest row names a curated bundle:

- `file` maps to `path` basename `<file>l.Rda`.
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
