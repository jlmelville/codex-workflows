#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

run_benchmark_smoke() {
  local script="${repo_dir}/skills/r-performance-workflow/scripts/benchmark-evidence.R"
  local smoke_dir="${tmp_root}/benchmark"
  local cases="${smoke_dir}/cases.R"
  local out_prefix="${smoke_dir}/evidence"
  local alias_cases="${smoke_dir}/alias-cases.R"
  local alias_prefix="${smoke_dir}/alias-evidence"
  local sentinel="${smoke_dir}/evidence-work-started"
  local stdout_file="${smoke_dir}/alias.stdout"
  local stderr_file="${smoke_dir}/alias.stderr"

  require_command Rscript
  require_command ln
  mkdir -p "${smoke_dir}"
  cat >"${cases}" <<'RS'
benchmark_metadata <- list(scope = "smoke")
benchmark_cases <- list(
  base = function() {
    Sys.sleep(0.01)
    sum(1:3)
  }
)
RS
  cat >"${alias_cases}" <<'RS'
sentinel <- Sys.getenv("BENCHMARK_SMOKE_SENTINEL")
if (nzchar(sentinel)) {
  writeLines("sourced", sentinel)
}
benchmark_cases <- list(base = function() sum(1:3))
RS

  Rscript --vanilla "${script}" --help >/dev/null
  Rscript --vanilla "${script}" "${cases}" --reps 1 --out "${out_prefix}" >/dev/null
  if Rscript --vanilla "${script}" "${cases}" --baseline missing --out "${out_prefix}-missing" >/dev/null 2>&1; then
    echo "benchmark-evidence.R should fail for an unknown baseline" >&2
    return 1
  fi
  [[ -s "${out_prefix}.csv" ]] || fail_assertion
  [[ -s "${out_prefix}.md" ]] || fail_assertion

  printf '%s\n' 'preserved' >"${alias_prefix}.csv"
  ln "${alias_prefix}.csv" "${alias_prefix}.md"
  if BENCHMARK_SMOKE_SENTINEL="${sentinel}" \
    Rscript --vanilla "${script}" "${alias_cases}" --out "${alias_prefix}" \
    >"${stdout_file}" 2>"${stderr_file}"; then
    echo "benchmark-evidence.R should reject aliased output files" >&2
    return 1
  fi
  [[ ! -e "${sentinel}" ]] || fail_assertion
  [[ ! -s "${stdout_file}" ]] || fail_assertion
  grep -Fq "existing outputs alias the same filesystem object" "${stderr_file}"
  [[ "$(<"${alias_prefix}.csv")" == "preserved" ]] || fail_assertion
  [[ "$(<"${alias_prefix}.md")" == "preserved" ]] || fail_assertion

  if BENCHMARK_SMOKE_SENTINEL="${sentinel}" \
    Rscript --vanilla "${script}" "${alias_cases}" --out "" \
    >"${stdout_file}" 2>"${stderr_file}"; then
    echo "benchmark-evidence.R should reject an empty output prefix" >&2
    return 1
  fi
  [[ ! -e "${sentinel}" ]] || fail_assertion
  [[ ! -s "${stdout_file}" ]] || fail_assertion
  grep -Fq -- "--out must be a non-empty path prefix" "${stderr_file}"
}

require_command python3
run_benchmark_smoke
python3 "${repo_dir}/scripts/test-benchmark-evidence.py"
python3 "${repo_dir}/scripts/test-subprocess-evidence.py"
python3 "${repo_dir}/skills/r-performance-workflow/scripts/subprocess-evidence.py" --help >/dev/null
python3 "${repo_dir}/skills/r-performance-workflow/scripts/subprocess-evidence.py" --self-test >/dev/null
