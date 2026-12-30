#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

run_long_process_observer_smoke() {
  local script="${repo_dir}/skills/r-package-workflow/scripts/observe-long-r-process.sh"
  local state_dir="${tmp_root}/long-process-state"
  local output="${tmp_root}/long-process.stdout"
  local stderr_file="${tmp_root}/long-process.stderr"
  local sleep_pid
  local command_status

  mkdir -p "${state_dir}"
  printf '%s\n' old >"${state_dir}/old-checkpoint.rds"
  printf '%s\n' new >"${state_dir}/new-checkpoint.rds"

  "${script}" --help >/dev/null
  assert_usage_error \
    "long-process-invalid-pid" \
    "PID must be a positive integer" \
    "${script}" 0
  assert_usage_error \
    "long-process-missing-root" \
    "state root is not a directory" \
    "${script}" "$$" --state-root "${state_dir}/missing"

  if [[ "$(uname -s)" != "Linux" ]]; then
    if "${script}" "$$" >"${output}" 2>"${stderr_file}"; then
      echo "observe-long-r-process.sh should reject an unsupported platform" >&2
      return 1
    else
      command_status=$?
    fi
    [[ "${command_status}" -eq 1 ]] || fail_assertion
    [[ ! -s "${output}" ]] || fail_assertion
    grep -Fq 'Linux is required' "${stderr_file}"
    return 0
  fi

  sleep 30 &
  sleep_pid=$!
  if ! "${script}" "${sleep_pid}" --state-root "${state_dir}" >"${output}"; then
    kill "${sleep_pid}" 2>/dev/null || true
    wait "${sleep_pid}" 2>/dev/null || true
    return 1
  fi
  kill "${sleep_pid}" 2>/dev/null || true
  wait "${sleep_pid}" 2>/dev/null || true
  grep -Eq $'^snapshot_utc\t[0-9]{4}-[0-9]{2}-[0-9]{2}T' "${output}"
  grep -Fq $'parent\t'"${sleep_pid}"$'\t' "${output}"
  grep -Fq $'descendant_count\t0' "${output}"
  grep -Fq $'state_root\t'"${state_dir}" "${output}"
  grep -Fq $'filesystem_kib\t' "${output}"
  grep -Fq 'new-checkpoint.rds' "${output}"

  "${script}" "$$" >"${output}"
  grep -Eq $'^descendant_count\t[1-9][0-9]*$' "${output}"

  if "${script}" 999999999 >"${output}" 2>"${stderr_file}"; then
    echo "observe-long-r-process.sh should reject an unavailable process" >&2
    return 1
  else
    command_status=$?
  fi
  [[ "${command_status}" -eq 1 ]] || fail_assertion
  [[ ! -s "${output}" ]] || fail_assertion
  grep -Fq 'process is not running or not visible: 999999999' "${stderr_file}"
}

run_r_package_check_smoke() {
  local script="${repo_dir}/skills/r-package-workflow/scripts/check-r-package.sh"
  local audit="${repo_dir}/skills/r-package-workflow/scripts/audit-generated-r-files.sh"
  local pkg_repo="${tmp_root}/r-package-check"
  local pkg_dir="${pkg_repo}/pkg"
  local empty_dir="${tmp_root}/r-package-check-empty"
  local fake_bin="${tmp_root}/r-package-check-bin"
  local log="${tmp_root}/r-package-check.log"
  local audit_output
  local wrong_dir
  local command_status

  mkdir -p \
    "${pkg_dir}/R" "${pkg_dir}/src" "${pkg_dir}/.github/workflows" \
    "${empty_dir}" "${fake_bin}"
  printf '%s\n' 'Package: tiny' 'Version: 0.0.0' >"${pkg_dir}/DESCRIPTION"
  printf '%s\n' '# generated fixture' >"${pkg_dir}/R/RcppExports.R"
  cat >"${pkg_dir}/.github/workflows/check.yml" <<'EOF_WORKFLOW'
name: check
on: push
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - run: echo ok
EOF_WORKFLOW

  for command_name in Rscript air actionlint zizmor; do
    cat >"${fake_bin}/${command_name}" <<'EOF_COMMAND'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$(basename "$0") $*" >>"${SMOKE_LOG}"
EOF_COMMAND
    chmod +x "${fake_bin}/${command_name}"
  done

  : >"${log}"
  (
    cd "${pkg_dir}"
    PATH="${fake_bin}:${PATH}" SMOKE_LOG="${log}" "${script}" fast >/dev/null
  )
  [[ "$(wc -l <"${log}")" -eq 2 ]] || fail_assertion
  grep -Fq 'Rscript -e Rcpp::compileAttributes()' "${log}"
  grep -Fq 'Rscript -e testthat::test_local()' "${log}"

  rm "${pkg_dir}/R/RcppExports.R"
  printf '%s\n' '# generated cpp11 R fixture' >"${pkg_dir}/R/cpp11.R"
  printf '%s\n' '// generated cpp11 C++ fixture' >"${pkg_dir}/src/cpp11.cpp"
  : >"${log}"
  (
    cd "${pkg_dir}"
    PATH="${fake_bin}:${PATH}" SMOKE_LOG="${log}" "${script}" fast >/dev/null
  )
  [[ "$(wc -l <"${log}")" -eq 2 ]] || fail_assertion
  grep -Fq 'Rscript -e cpp11::cpp_register()' "${log}"
  grep -Fq 'Rscript -e testthat::test_local()' "${log}"

  git -C "${pkg_repo}" init --quiet
  git -C "${pkg_dir}" config status.showUntrackedFiles no
  mkdir -p "${pkg_dir}/man"
  touch "${pkg_dir}/NAMESPACE" "${pkg_dir}/man/example.Rd"
  git -C "${pkg_dir}" add -- NAMESPACE
  audit_output="$(cd "${pkg_dir}" && "${audit}")"
  grep -Fxq 'A  NAMESPACE' <<<"${audit_output}"
  grep -Fxq '?? man/example.Rd' <<<"${audit_output}"
  grep -Fq 'R/cpp11.R' <<<"${audit_output}"
  grep -Fq 'src/cpp11.cpp' <<<"${audit_output}"

  for wrong_dir in "${pkg_dir}/R" "${pkg_repo}"; do
    if (cd "${wrong_dir}" && "${audit}") >"${tmp_root}/audit.stdout" 2>"${tmp_root}/audit.stderr"; then
      echo "generated-file audit unexpectedly succeeded in ${wrong_dir}" >&2
      return 1
    else
      command_status=$?
    fi
    [[ "${command_status}" -eq 2 && ! -s "${tmp_root}/audit.stdout" ]] || fail_assertion
    grep -Fq 'run from an R package root' "${tmp_root}/audit.stderr"
  done

  git init --bare --quiet "${tmp_root}/bare.git"
  if (cd "${tmp_root}/bare.git" && "${audit}") >"${tmp_root}/audit.stdout" 2>"${tmp_root}/audit.stderr"; then
    echo "generated-file audit unexpectedly succeeded in a bare repository" >&2
    return 1
  else
    command_status=$?
  fi
  [[ "${command_status}" -eq 128 && ! -s "${tmp_root}/audit.stdout" && -s "${tmp_root}/audit.stderr" ]] || fail_assertion

  printf '%s\n' '# generated Rcpp fixture' >"${pkg_dir}/R/RcppExports.R"
  : >"${log}"
  if (
    cd "${pkg_dir}" &&
      PATH="${fake_bin}:${PATH}" SMOKE_LOG="${log}" "${script}" fast \
        >/dev/null 2>"${tmp_root}/r-package-mixed.stderr"
  ); then
    echo "check-r-package.sh should reject mixed binding families" >&2
    return 1
  fi
  [[ ! -s "${log}" ]] || fail_assertion
  grep -Fq 'both Rcpp and cpp11 generated bindings are present' \
    "${tmp_root}/r-package-mixed.stderr"
  rm "${pkg_dir}/R/RcppExports.R"

  : >"${log}"
  (
    cd "${pkg_dir}"
    PATH="${fake_bin}:${PATH}" SMOKE_LOG="${log}" "${script}" full >/dev/null
  )
  [[ "$(wc -l <"${log}")" -eq 5 ]] || fail_assertion
  grep -Fq 'air format . --check' "${log}"
  grep -Fq 'lintr::lint_package()' "${log}"
  grep -Fq \
    'Rscript -e check <- devtools::check(document = FALSE, args = c("--no-manual"), error_on = "note")' \
    "${log}"

  mv "${fake_bin}/air" "${fake_bin}/air.saved"
  : >"${log}"
  if (
    cd "${pkg_dir}" &&
      PATH="${fake_bin}:/usr/bin:/bin" SMOKE_LOG="${log}" "${script}" full \
        >/dev/null 2>"${tmp_root}/r-package-air.stderr"
  ); then
    command_status=0
  else
    command_status=$?
  fi
  mv "${fake_bin}/air.saved" "${fake_bin}/air"
  if [[ "${command_status}" -eq 0 ]]; then
    echo "check-r-package.sh full should require Air" >&2
    return 1
  fi
  [[ "${command_status}" -eq 2 ]] || fail_assertion
  [[ ! -s "${log}" ]] || fail_assertion
  grep -Fq 'air is required for full mode' \
    "${tmp_root}/r-package-air.stderr"

  : >"${log}"
  (
    cd "${pkg_dir}"
    PATH="${fake_bin}:${PATH}" SMOKE_LOG="${log}" "${script}" ci >/dev/null
  )
  grep -Fq 'actionlint ' "${log}"
  grep -Fq 'zizmor -qq --no-progress --collect=workflows,dependabot --strict-collection .github/workflows' "${log}"

  if (cd "${pkg_dir}" && "${script}" unknown >/dev/null 2>&1); then
    echo "check-r-package.sh should reject an unknown mode" >&2
    return 1
  fi
  if (cd "${empty_dir}" && "${script}" fast >/dev/null 2>&1); then
    echo "check-r-package.sh should require DESCRIPTION" >&2
    return 1
  fi
}

require_command python3
"${repo_dir}/skills/r-package-workflow/scripts/check-r-package.sh" --help >/dev/null
run_long_process_observer_smoke
run_r_package_check_smoke
python3 "${repo_dir}/scripts/test-r-package-check.py"
