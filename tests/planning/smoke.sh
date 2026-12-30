#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

run_patch_identity_smoke() {
  local script="${repo_dir}/skills/planning-workflow/scripts/patch-identity.rb"
  local smoke_dir="${tmp_root}/patch-identity"
  local stdout_file="${smoke_dir}/stdout"
  local stderr_file="${smoke_dir}/stderr"
  local first_digest
  local second_digest
  local changed_digest
  local command_status
  local newline_name=$'line\nbreak.txt'
  local system_ruby_version

  require_command git
  require_command ruby
  mkdir -p "${smoke_dir}/repo"
  git -C "${smoke_dir}/repo" init -q
  git -C "${smoke_dir}/repo" config user.email smoke@example.invalid
  git -C "${smoke_dir}/repo" config user.name "Smoke Test"
  printf '%s\n' baseline >"${smoke_dir}/repo/tracked.txt"
  git -C "${smoke_dir}/repo" add tracked.txt
  git -C "${smoke_dir}/repo" commit -q -m baseline
  printf '%s\n' modified >"${smoke_dir}/repo/tracked.txt"
  printf '%s\n' new >"${smoke_dir}/repo/new-test.R"
  printf '%s\n' newline >"${smoke_dir}/repo/${newline_name}"
  printf '%s\n' unrelated >"${smoke_dir}/repo/unrelated.md"

  assert_usage_error \
    "patch-identity-extra-argument" \
    "patch-identity.rb: invalid argument: unexpected argument: extra" \
    "${script}" extra

  mkdir -p "${smoke_dir}/conflicting-ruby"
  printf '%s\n' '0.0.0-unavailable' >"${smoke_dir}/conflicting-ruby/.ruby-version"
  (cd "${smoke_dir}/conflicting-ruby" && "${script}" --help >/dev/null)

  if (
    cd "${smoke_dir}/repo" && "${script}" \
      --include-untracked new-test.R \
      --include-untracked new-test.R \
      >"${stdout_file}" 2>"${stderr_file}"
  ); then
    echo "patch-identity.rb should reject duplicate included paths" >&2
    return 1
  else
    command_status=$?
  fi
  [[ "${command_status}" -eq 1 ]] || fail_assertion
  [[ ! -s "${stdout_file}" ]] || fail_assertion
  grep -Fq 'duplicate included path: "new-test.R"' "${stderr_file}"

  if [[ -x /usr/bin/ruby ]]; then
    system_ruby_version="$(/usr/bin/ruby -e 'print RUBY_VERSION')"
    if [[ "${system_ruby_version}" != "3.3.12" ]]; then
      if /usr/bin/ruby "${script}" --help >"${stdout_file}" 2>"${stderr_file}"; then
        echo "patch-identity.rb should reject explicit Ruby ${system_ruby_version}" >&2
        return 1
      fi
      [[ ! -s "${stdout_file}" ]] || fail_assertion
      grep -Fq "CRuby 3.3.12 is required; detected" "${stderr_file}"
      grep -Fq "resolved interpreter:" "${stderr_file}"
    fi
  fi

  if (cd "${smoke_dir}/repo" && "${script}" >"${stdout_file}" 2>"${stderr_file}"); then
    echo "patch-identity.rb should reject uncategorized untracked files" >&2
    return 1
  else
    command_status=$?
  fi
  [[ "${command_status}" -eq 1 ]] || fail_assertion
  [[ ! -s "${stdout_file}" ]] || fail_assertion
  grep -Fq "uncategorized untracked path" "${stderr_file}"

  first_digest="$({
    cd "${smoke_dir}/repo" && "${script}" \
      --include-untracked new-test.R \
      --include-untracked "${newline_name}" \
      --exclude-untracked unrelated.md
  } 2>"${stderr_file}")"
  [[ "${first_digest}" =~ ^[0-9a-f]{64}$ ]] || fail_assertion
  grep -Fq "baseline:" "${stderr_file}"
  grep -Fq 'included untracked: "new-test.R"' "${stderr_file}"
  grep -Fq 'excluded untracked: "unrelated.md"' "${stderr_file}"
  second_digest="$({
    cd "${smoke_dir}/repo" && "${script}" \
      --include-untracked new-test.R \
      --include-untracked "${newline_name}" \
      --exclude-untracked unrelated.md
  } 2>/dev/null)"
  [[ "${second_digest}" == "${first_digest}" ]] || fail_assertion

  printf '%s\n' changed >"${smoke_dir}/repo/new-test.R"
  changed_digest="$({
    cd "${smoke_dir}/repo" && "${script}" \
      --include-untracked new-test.R \
      --include-untracked "${newline_name}" \
      --exclude-untracked unrelated.md
  } 2>/dev/null)"
  [[ "${changed_digest}" =~ ^[0-9a-f]{64}$ ]] || fail_assertion
  [[ "${changed_digest}" != "${first_digest}" ]] || fail_assertion

  git -C "${smoke_dir}/repo" add tracked.txt
  if (
    cd "${smoke_dir}/repo" && "${script}" \
      --include-untracked new-test.R \
      --include-untracked "${newline_name}" \
      --exclude-untracked unrelated.md \
      >"${stdout_file}" 2>"${stderr_file}"
  ); then
    echo "patch-identity.rb should reject a non-clean index" >&2
    return 1
  else
    command_status=$?
  fi
  [[ "${command_status}" -eq 1 ]] || fail_assertion
  [[ ! -s "${stdout_file}" ]] || fail_assertion
  grep -Fq "the index is not clean" "${stderr_file}"
}

require_command python3
run_patch_identity_smoke
python3 "${repo_dir}/scripts/test-patch-identity.py"
