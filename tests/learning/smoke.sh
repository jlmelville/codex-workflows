#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

run_retro_state_smoke() {
  local script="${repo_dir}/skills/skill-retro/scripts/retro-state.rb"
  local smoke_dir="${tmp_root}/retro-state"
  local state_root="${smoke_dir}/state"
  local observation="${smoke_dir}/observation.md"
  local fallback="${smoke_dir}/fallback.md"
  local audit="${smoke_dir}/audit.md"
  local observation_path
  local audit_path
  local guard_stdout="${smoke_dir}/guard.stdout"
  local guard_stderr="${smoke_dir}/guard.stderr"
  local system_ruby_version

  require_command ruby
  mkdir -p "${smoke_dir}"
  "${script}" --help >/dev/null
  assert_usage_error \
    "retro-state-invalid-option" \
    "retro-state.rb: invalid option: --bogus" \
    "${script}" init --bogus
  assert_usage_error \
    "retro-state-extra-argument" \
    "retro-state.rb: invalid argument: unexpected argument: extra" \
    "${script}" init extra
  assert_usage_error \
    "retro-state-unknown-command" \
    "retro-state.rb: unknown command: unknown" \
    "${script}" unknown
  assert_usage_error \
    "retro-state-inapplicable-option" \
    "retro-state.rb: invalid option: --file is not valid for validate" \
    "${script}" validate --file ignored
  assert_usage_error \
    "retro-state-inapplicable-threshold" \
    "retro-state.rb: invalid option: --archive-threshold is not valid for validate" \
    "${script}" validate --archive-threshold 10
  "${script}" template observation >"${observation}"
  "${script}" template verification-decision | rg -q 'record_type: verification-decision'
  "${script}" template audit >"${audit}"

  if (
    unset CODEX_WORKFLOWS_STATE_DIR
    "${script}" record-observation --file "${observation}" >"${fallback}" 2>/dev/null
  ); then
    echo "retro-state record-observation should report fallback when the state root is unset" >&2
    return 1
  else
    local fallback_status=$?
    if [[ "${fallback_status}" -ne 2 ]]; then
      echo "retro-state unset-root fallback should exit 2, got ${fallback_status}" >&2
      return 1
    fi
  fi
  [[ -s "${fallback}" ]] || fail_assertion
  rg -q 'record_type: observation' "${fallback}"
  rg -q 'Short observation title' "${fallback}"

  CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" init >/dev/null
  observation_path="$(CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" record-observation --file "${observation}")"
  [[ -s "${observation_path}" ]] || fail_assertion
  CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" pending | rg -q 'Short observation title'
  local observation_id
  local decision="${smoke_dir}/decision.md"
  observation_id="$(basename "${observation_path}" .md)"
  CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" prepare-decision \
    --id "${observation_id}" --verdict no-change --rationale "Reviewed smoke observation." >"${decision}"
  CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" process \
    --id "${observation_id}" --decision "${decision}" >/dev/null
  if CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" pending | rg -q "${observation_id}"; then
    echo "reviewed observation should not remain in the inbox" >&2
    return 1
  fi
  audit_path="$(CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" record-audit --file "${audit}")"
  [[ -s "${audit_path}" ]] || fail_assertion
  CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" audits | rg -q "$(basename "${audit_path}" .md)"
  CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" artifact-audit-status \
    --archive-threshold 1 | rg -q '^due'
  CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" verification-opportunities \
    --destination skill-retro >/dev/null
  CODEX_WORKFLOWS_STATE_DIR="${state_root}" "${script}" validate >/dev/null
  "${script}" self-test >/dev/null

  mkdir -p "${smoke_dir}/conflicting-ruby"
  printf '%s\n' '0.0.0-unavailable' >"${smoke_dir}/conflicting-ruby/.ruby-version"
  (cd "${smoke_dir}/conflicting-ruby" && "${script}" --help >/dev/null)

  if [[ -x /usr/bin/ruby ]]; then
    system_ruby_version="$(/usr/bin/ruby -e 'print RUBY_VERSION')"
    if [[ "${system_ruby_version}" != "3.3.12" ]]; then
      if /usr/bin/ruby "${script}" --help >"${guard_stdout}" 2>"${guard_stderr}"; then
        echo "retro-state.rb should reject explicit Ruby ${system_ruby_version}" >&2
        return 1
      fi
      [[ ! -s "${guard_stdout}" ]] || fail_assertion
      grep -Fq "CRuby 3.3.12 is required; detected" "${guard_stderr}"
      grep -Fq "resolved interpreter:" "${guard_stderr}"
    fi
  fi

  mkdir -p "${smoke_dir}/git-root/.git"
  printf '%s\n' 'ref: refs/heads/main' >"${smoke_dir}/git-root/.git/HEAD"
  if CODEX_WORKFLOWS_STATE_DIR="${smoke_dir}/git-root/state" "${script}" init >/dev/null 2>&1; then
    echo "retro-state should refuse a state root inside a Git worktree" >&2
    return 1
  fi
}

require_command python3
run_retro_state_smoke
python3 "${repo_dir}/scripts/test-session-sample.py"
python3 "${repo_dir}/scripts/test-session-messages.py"
