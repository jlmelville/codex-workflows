#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

run_manifest_smoke() {
  local script="${repo_dir}/skills/local-r-dataset-manifest/scripts/validate_manifest.R"
  local smoke_dir="${tmp_root}/manifest"
  local manifest="${smoke_dir}/manifest.tsv"
  local draft="${smoke_dir}/draft.tsv"
  local outside_manifest="${smoke_dir}/outside.tsv"
  local outside_draft="${smoke_dir}/outside-draft.tsv"
  local before="${smoke_dir}/manifest.before"
  local stdout_file="${smoke_dir}/manifest.stdout"
  local stderr_file="${smoke_dir}/manifest.stderr"

  require_command Rscript
  mkdir -p "${smoke_dir}"
  Rscript --vanilla - "${smoke_dir}" <<'RS'
args <- commandArgs(TRUE)
root <- args[[1L]]

tiny <- list(
  X = matrix(1:4, nrow = 2),
  Y = 1:2,
  nn = list(
    idx = matrix(1L, nrow = 2, ncol = 150),
    dist = matrix(0, nrow = 2, ncol = 150)
  )
)
bundle <- file.path(root, "tinyl.Rda")
save(tiny, file = bundle)

manifest <- data.frame(
  file = "tiny",
  path = bundle,
  basename = "tinyl.Rda",
  X_nrow = 2,
  X_ncol = 2,
  Y_nrow = 2,
  Y_ncol = "",
  Y_length = 2,
  Y_class = "integer",
  Y_colnames = "",
  color_by = "",
  nn_idx_dim = "2x150",
  nn_dist_dim = "2x150",
  nn_k = 150,
  notes = "",
  check.names = FALSE,
  stringsAsFactors = FALSE
)
write.table(
  manifest,
  file = file.path(root, "manifest.tsv"),
  sep = "\t",
  quote = TRUE,
  row.names = FALSE,
  na = ""
)

extended <- cbind(source_release = "001", manifest)
write.table(extended, file.path(root, "extended.expected"), sep = "\t", row.names = FALSE)
extended$nn_k <- 2L
write.table(extended, file.path(root, "extended.tsv"), sep = "\t", row.names = FALSE)
names(extended)[1L] <- "notes"
write.table(extended, file.path(root, "duplicate-column.tsv"), sep = "\t", row.names = FALSE)
write.table(rbind(manifest, manifest), file.path(root, "duplicate-dataset.tsv"),
            sep = "\t", row.names = FALSE)

invalid_manifest <- manifest[rep(1L, 3L), , drop = FALSE]
invalid_manifest$file <- c("array_graph", "vector_graph", "missing_graph")
invalid_manifest$basename <- paste0(invalid_manifest$file, "l.Rda")
invalid_manifest$path <- file.path(root, invalid_manifest$basename)
array_graph <- tiny
array_graph$nn$idx <- array(1L, c(2L, 150L, 2L))
array_graph$nn$dist <- array(0, c(2L, 150L, 2L))
save(array_graph, file = invalid_manifest$path[[1L]])
vector_graph <- tiny
vector_graph$nn$idx <- as.vector(tiny$nn$idx)
save(vector_graph, file = invalid_manifest$path[[2L]])
write.table(invalid_manifest, file.path(root, "invalid.tsv"), sep = "\t", row.names = FALSE)

null_bundle <- NULL
null_path <- file.path(root, "null_bundlel.Rda")
save(null_bundle, file = null_path)
null_row <- transform(manifest, file = "null_bundle", path = null_path, basename = basename(null_path))
write.table(rbind(manifest, null_row), file.path(root, "mixed.tsv"), sep = "\t", row.names = FALSE)

outside_root <- paste0(root, "-outside")
dir.create(outside_root)
outside_bundle <- file.path(outside_root, "tinyl.Rda")
save(tiny, file = outside_bundle)
outside_manifest <- manifest
outside_manifest$path <- outside_bundle
write.table(
  outside_manifest,
  file = file.path(root, "outside.tsv"),
  sep = "\t",
  quote = TRUE,
  row.names = FALSE,
  na = ""
)
RS

  cp "${smoke_dir}/mixed.tsv" "${before}"
  if Rscript --vanilla "${script}" --manifest "${smoke_dir}/mixed.tsv" \
    --draft "${draft}" --replace >"${stdout_file}" 2>"${stderr_file}"; then
    echo "validate_manifest.R accepted a NULL bundle during replacement" >&2
    return 1
  fi
  grep -Fq 'null_bundle is NULL' "${stdout_file}"
  cmp -s "${smoke_dir}/mixed.tsv" "${before}"
  [[ ! -e "${draft}" ]] || fail_assertion

  local first_home="${tmp_root}/home one"
  local other_config="${tmp_root}/other user's config"
  local settings="${other_config}/codex-workflows/resources.json"
  mkdir -p "${first_home}/.config/codex-workflows" "${other_config}/codex-workflows"
  Rscript --vanilla "${script}" --help >/dev/null
  if HOME="${first_home}" XDG_CONFIG_HOME='' Rscript --vanilla "${script}" \
    --draft "${draft}" >"${stdout_file}" 2>"${stderr_file}"; then
    echo "validate_manifest.R guessed a manifest for an unconfigured user" >&2
    return 1
  fi
  grep -Fq -- '--manifest PATH' "${stderr_file}"
  [[ ! -e "${draft}" ]] || fail_assertion

  python3 - "${manifest}" "${first_home}" "${settings}" <<'PY'
import json
from pathlib import Path
import sys

manifest, home, settings = map(Path, sys.argv[1:])
for config, name in [(home / ".config/codex-workflows/resources.json", manifest),
                     (settings, manifest.with_name("invalid.tsv"))]:
    config.write_text(json.dumps({"r_datasets": {"manifest": str(name)}}))
PY
  HOME="${first_home}" XDG_CONFIG_HOME='' Rscript --vanilla "${script}" --draft "${draft}" >/dev/null
  grep -Fq 'tinyl.Rda' "${draft}"
  HOME="${first_home}" XDG_CONFIG_HOME='' Rscript --vanilla --default-packages=NULL \
    "${repo_dir}/scripts/test-shared-benchmarks.R" "${script%/*}/benchmarks.R" \
    "${smoke_dir}" "${first_home}/.config/codex-workflows/resources.json"
  if HOME="${first_home}" XDG_CONFIG_HOME="${other_config}" Rscript --vanilla "${script}" \
    --draft "${smoke_dir}/other.tsv" >"${stdout_file}" 2>"${stderr_file}"; then
    echo "validate_manifest.R ignored the second installation's configuration" >&2
    return 1
  fi
  grep -Fq 'missing_graph ->' "${stdout_file}"
  [[ ! -e "${smoke_dir}/other.tsv" ]] || fail_assertion
  printf '{"r_datasets":{"manifest":"%s/absent.tsv"}}\n' "${smoke_dir}" >"${settings}"
  if XDG_CONFIG_HOME="${other_config}" Rscript --vanilla "${script}" \
    --draft "${smoke_dir}/other.tsv" >"${stdout_file}" 2>"${stderr_file}"; then
    echo "validate_manifest.R silently replaced a missing configured manifest" >&2
    return 1
  fi
  grep -Fq 'absent.tsv' "${stderr_file}"
  [[ ! -e "${smoke_dir}/absent.tsv" && ! -e "${smoke_dir}/other.tsv" ]] || fail_assertion
  local invalid
  for invalid in '{' '{}' '{"r_datasets":{"manifest":"relative.tsv"}}' '{"r_datasets":{"manifest":["/a"]}}'; do
    printf '%s\n' "${invalid}" >"${settings}"
    if XDG_CONFIG_HOME="${other_config}" Rscript --vanilla "${script}" \
      --draft "${smoke_dir}/other.tsv" >"${stdout_file}" 2>"${stderr_file}"; then
      echo "validate_manifest.R accepted invalid settings" >&2
      return 1
    fi
    grep -Fq 'r_datasets.manifest' "${stderr_file}"
    [[ ! -e "${smoke_dir}/other.tsv" ]] || fail_assertion
  done
  # An explicit manifest works even when the default configuration cannot be used.
  XDG_CONFIG_HOME="${other_config}" Rscript --vanilla "${script}" \
    --manifest "${manifest}" \
    --draft "${draft}" \
    --max-rows 1 >/dev/null
  [[ -s "${draft}" ]] || fail_assertion

  # Protect both the selected bundle and an alias of a bundle beyond the row limit.
  local bundle
  ln -s "${smoke_dir}/null_bundlel.Rda" "${smoke_dir}/alias.tsv"
  for bundle in "${smoke_dir}/tinyl.Rda" "${smoke_dir}/alias.tsv"; do
    cp "${bundle}" "${before}"
    if Rscript --vanilla "${script}" --manifest "${smoke_dir}/mixed.tsv" \
      --max-rows 1 --draft "${bundle}" >"${stdout_file}" 2>"${stderr_file}"; then
      echo "validate_manifest.R accepted a dataset as the draft destination" >&2
      return 1
    fi
    grep -Fq -- '--draft must not name a dataset' "${stderr_file}"
    cmp "${bundle}" "${before}"
  done

  if Rscript --vanilla "${script}" \
    --manifest "${smoke_dir}/invalid.tsv" \
    --draft "${smoke_dir}/invalid-draft.tsv" >"${stdout_file}" 2>"${stderr_file}"; then
    echo "validate_manifest.R should reject malformed neighbor shapes" >&2
    return 1
  fi
  grep -Fq "nn\$idx is not nrow(X) x 150: 2x150x2" "${stdout_file}"
  grep -Fq "nn\$dist is not nrow(X) x 150: 2x150x2" "${stdout_file}"
  grep -Fq "vector_graph ->" "${stdout_file}"
  grep -Fq "expected file is missing: ${smoke_dir}/missing_graphl.Rda" "${stdout_file}"
  [[ ! -e "${smoke_dir}/invalid-draft.tsv" ]] || fail_assertion

  cp "${manifest}" "${before}"
  if Rscript --vanilla "${script}" \
    --manifest "${manifest}" \
    --draft "${smoke_dir}/partial.tsv" \
    --max-rows 1 \
    --replace >"${stdout_file}" 2>"${stderr_file}"; then
    echo "validate_manifest.R should reject partial replacement" >&2
    return 1
  fi
  cmp -s "${manifest}" "${before}"
  [[ ! -e "${smoke_dir}/partial.tsv" ]] || fail_assertion
  grep -Fq -- "--replace cannot be combined with --max-rows" "${stderr_file}"

  Rscript --vanilla "${script}" --manifest "${manifest}" --draft /dev/null >/dev/null
  cmp -s "${manifest}" "${before}"
  if Rscript --vanilla "${script}" --manifest "${manifest}" --draft /dev/null \
    --replace >"${stdout_file}" 2>"${stderr_file}"; then
    echo "validate_manifest.R accepted a discard destination for replacement" >&2
    return 1
  fi
  grep -Fq '/dev/null' "${stderr_file}"
  cmp -s "${manifest}" "${before}"

  head -n 1 "${manifest}" >"${smoke_dir}/empty.tsv"
  cp "${smoke_dir}/empty.tsv" "${smoke_dir}/empty.before"
  if Rscript --vanilla "${script}" --manifest "${smoke_dir}/empty.tsv" \
    --replace >"${stdout_file}" 2>"${stderr_file}"; then
    echo "validate_manifest.R replaced an empty manifest" >&2
    return 1
  fi
  grep -Fq 'no data rows' "${stderr_file}"
  cmp -s "${smoke_dir}/empty.tsv" "${smoke_dir}/empty.before"

  Rscript --vanilla "${script}" --manifest "${smoke_dir}/extended.tsv" \
    --draft "${draft}" --replace >/dev/null
  cmp "${smoke_dir}/extended.expected" "${draft}"
  cmp "${draft}" "${smoke_dir}/extended.tsv"

  local duplicate input
  for duplicate in "column: notes" "dataset: tiny"; do
    input="${smoke_dir}/duplicate-${duplicate%%:*}.tsv"
    cp "${input}" "${before}"
    if Rscript --vanilla "${script}" --manifest "${input}" \
      --draft "${smoke_dir}/duplicate-draft.tsv" --replace >"${stdout_file}" 2>"${stderr_file}"; then
      echo "validate_manifest.R accepted duplicate manifest ${duplicate}" >&2
      return 1
    fi
    grep -Fq "duplicate manifest ${duplicate}" "${stderr_file}"
    cmp "${input}" "${before}"
    [[ ! -e "${smoke_dir}/duplicate-draft.tsv" ]] || fail_assertion
  done

  if Rscript --vanilla "${script}" \
    --manifest "${outside_manifest}" \
    --draft "${outside_draft}" >"${stdout_file}" 2>"${stderr_file}"; then
    echo "validate_manifest.R should reject a sibling-prefix bundle path" >&2
    return 1
  fi
  grep -Fq "path is outside data root" "${stdout_file}"
  [[ ! -e "${outside_draft}" ]] || fail_assertion

  Rscript --vanilla "${script}" \
    --manifest "${manifest}" \
    --draft "${smoke_dir}/replacement.tsv" \
    --replace >"${stdout_file}"
  grep -Fq "replaced ${manifest}" "${stdout_file}"
  cmp -s "${manifest}" "${smoke_dir}/replacement.tsv"
  Rscript --vanilla "${script}" --manifest "${manifest}" --draft "${draft}" >/dev/null

  cp "${manifest}" "${before}"
  chmod a-w "${smoke_dir}"
  local write_failure_status=0
  if Rscript --vanilla "${script}" \
    --manifest "${manifest}" \
    --draft "${tmp_root}/manifest-write-failure-draft.tsv" \
    --replace >"${tmp_root}/manifest-write-failure.stdout" \
    2>"${tmp_root}/manifest-write-failure.stderr"; then
    write_failure_status=0
  else
    write_failure_status=$?
  fi
  chmod u+w "${smoke_dir}"
  if [[ "${write_failure_status}" -eq 0 ]]; then
    echo "validate_manifest.R should preserve the manifest on staging failure" >&2
    return 1
  fi
  cmp -s "${manifest}" "${before}"
  grep -Fq "failed to stage replacement beside manifest" \
    "${tmp_root}/manifest-write-failure.stderr"
}

run_manifest_smoke
