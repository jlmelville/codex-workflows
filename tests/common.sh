# shellcheck shell=bash

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${repo_dir}" || exit 1
tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/codex-skill-smoke.XXXXXX")"
tmp_root="$(cd "${tmp_root}" && pwd -P)"
trap 'rm -rf "${tmp_root}"' EXIT

# Bash 3.2 can continue past a false [[ ... ]] even with errexit enabled.
fail_assertion() {
  echo "$0:${BASH_LINENO[0]}: assertion failed in ${FUNCNAME[1]}" >&2
  exit 1
}

require_command() {
  local command_name="$1"

  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "${command_name} is required for skill script smoke tests" >&2
    return 1
  fi
}

assert_usage_error() {
  local label="$1"
  local expected="$2"
  local stdout_file="${tmp_root}/${label}.stdout"
  local stderr_file="${tmp_root}/${label}.stderr"
  local command_status
  shift 2

  if "$@" >"${stdout_file}" 2>"${stderr_file}"; then
    echo "${label} invalid invocation unexpectedly succeeded" >&2
    return 1
  else
    command_status=$?
  fi

  if [[ "${command_status}" -ne 2 ]]; then
    echo "${label} invalid invocation should exit 2, got ${command_status}" >&2
    return 1
  fi
  if [[ -s "${stdout_file}" ]]; then
    echo "${label} invalid invocation should not write standard output" >&2
    return 1
  fi
  if ! grep -Fq -- "${expected}" "${stderr_file}" || ! grep -Fq "Usage:" "${stderr_file}"; then
    echo "${label} invalid invocation did not print its diagnostic and usage" >&2
    return 1
  fi
  if grep -Fq "OptionParser::" "${stderr_file}"; then
    echo "${label} invalid invocation exposed an OptionParser exception" >&2
    return 1
  fi
}
