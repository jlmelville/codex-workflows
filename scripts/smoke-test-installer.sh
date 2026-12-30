#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "installer smoke: $*" >&2
  exit 1
}

[[ $# -le 1 ]] || fail "usage: $0 [--check-shell]"
case "${1:-}" in
  ''|--check-shell) ;;
  *) fail "usage: $0 [--check-shell]" ;;
esac

smoke_platform="$(uname -s)"
if [[ "${smoke_platform}" == Darwin ]]; then
  system_bash_version="$(/bin/bash -c 'printf "%s.%s" "${BASH_VERSINFO[0]}" "${BASH_VERSINFO[1]}"')"
  [[ "${system_bash_version}" == 3.2 ]] || fail "/bin/bash must provide Bash 3.2"
  if [[ "${BASH}" != /bin/bash ]]; then
    exec /bin/bash "$0" "$@"
  fi
fi

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/codex-installer-smoke.XXXXXX")"
tmp_root="$(cd "${tmp_root}" && pwd -P)"
trap 'rm -rf "${tmp_root}"' EXIT

smoke_original_path="${PATH}"
if [[ "${smoke_platform}" == Darwin ]]; then
  # Direct fixture execution uses env bash, so selecting only the runner is insufficient.
  mkdir "${tmp_root}/bash-bin"
  ln -s /bin/bash "${tmp_root}/bash-bin/bash"
  export PATH="${tmp_root}/bash-bin:${PATH}"
  # shellcheck disable=SC2016  # The child Bash must expand its own version.
  resolved_bash_version="$(/usr/bin/env bash -c 'printf "%s.%s" "${BASH_VERSINFO[0]}" "${BASH_VERSINFO[1]}"')"
  [[ "${resolved_bash_version}" == 3.2 ]] || fail "env bash must resolve to Bash 3.2"
fi

# Diagnose the runner and the real installer entry point without running all fixtures.
if [[ "${1:-}" == --check-shell ]]; then
  printf 'runner\t%s.%s\t%s\n' "${BASH_VERSINFO[0]}" "${BASH_VERSINFO[1]}" "${BASH}"
  cat >"${tmp_root}/shell-witness.sh" <<'EOF_SHELL_WITNESS'
printf 'installer\t%s.%s\t%s\n' "${BASH_VERSINFO[0]}" "${BASH_VERSINFO[1]}" "${BASH}" >>"${INSTALLER_SHELL_WITNESS}"
EOF_SHELL_WITNESS
  BASH_ENV="${tmp_root}/shell-witness.sh" INSTALLER_SHELL_WITNESS="${tmp_root}/shell-witness.out" \
    "${repo_dir}/install.sh" --help >/dev/null
  cat "${tmp_root}/shell-witness.out"
  exit 0
fi

assert_file_contains() {
  local file="$1"
  local needle="$2"

  if ! grep -F "${needle}" "${file}" >/dev/null; then
    echo "Expected ${file} to contain: ${needle}" >&2
    echo "--- ${file} ---" >&2
    cat "${file}" >&2
    exit 1
  fi
}

assert_file_not_contains() {
  local file="$1"
  local needle="$2"

  if grep -F "${needle}" "${file}" >/dev/null; then
    echo "Expected ${file} not to contain: ${needle}" >&2
    echo "--- ${file} ---" >&2
    cat "${file}" >&2
    exit 1
  fi
}

test_bash_resolution() {
  [[ "${smoke_platform}" == Darwin ]] || return 0
  local newer_bash newer_version newer_major newer_minor
  newer_bash="$(PATH="${smoke_original_path}" command -v bash)"
  # shellcheck disable=SC2016  # Inspect the candidate interpreter, not this runner.
  newer_version="$("${newer_bash}" -c 'printf "%s.%s" "${BASH_VERSINFO[0]}" "${BASH_VERSINFO[1]}"')"
  IFS=. read -r newer_major newer_minor <<<"${newer_version}"
  if ((newer_major < 3 || (newer_major == 3 && newer_minor <= 2))); then
    echo "Installer shell regression skipped: incoming PATH has no newer Bash." >&2
    return 0
  fi
  mkdir "${tmp_root}/newer-bash-bin"
  ln -s "${newer_bash}" "${tmp_root}/newer-bash-bin/bash"
  # This would leave installer subprocesses on the newer Bash if only the runner changed.
  env PATH="${tmp_root}/newer-bash-bin:${smoke_original_path}" \
    "${repo_dir}/scripts/smoke-test-installer.sh" --check-shell >"${tmp_root}/shell-resolution.out"
  assert_file_contains "${tmp_root}/shell-resolution.out" $'runner\t3.2\t'
  assert_file_contains "${tmp_root}/shell-resolution.out" $'installer\t3.2\t'
}

test_bash_resolution

# Check the checkout's own repository-local links before testing synthetic layouts.
checkout_home="${tmp_root}/checkout-home"
mkdir "${checkout_home}"
HOME="${checkout_home}" CODEX_HOME="${checkout_home}/.codex" \
  "${repo_dir}/install.sh" --dry-run >/dev/null

path_mode() {
  local path="$1"

  if stat -c '%a' "${path}" >/dev/null 2>&1; then
    stat -c '%a' "${path}"
  else
    stat -f '%Lp' "${path}"
  fi
}

assert_mode() {
  local path="$1"
  local expected="$2"
  local actual

  actual="$(path_mode "${path}")"

  [[ "${actual}" == "${expected}" ]] || fail "${path}: expected mode ${expected}, got ${actual}"
}

snapshot_tree() {
  local root="$1"
  local path relative type detail

  while IFS= read -r path; do
    relative="${path#"${root}"}"
    detail="-"

    if [[ -L "${path}" ]]; then
      type="symlink"
      detail="$(readlink "${path}")"
    elif [[ -d "${path}" ]]; then
      type="directory"
    elif [[ -f "${path}" ]]; then
      type="file"
      detail="$(cksum <"${path}")"
    else
      type="other"
    fi

    printf '%s\t%s\t%s\t%s\n' \
      "${relative}" "${type}" "$(path_mode "${path}")" "${detail}"
  done < <(find "${root}" -print | LC_ALL=C sort)
}

create_skill() {
  local fixture="$1"
  local name="$2"
  local body="$3"

  printf '%s\t%s\n' "${name}" "${4:-user}" >>"${fixture}/skill-scopes.tsv"

  mkdir -p "${fixture}/skills/${name}/scripts"
  cat >"${fixture}/skills/${name}/SKILL.md" <<EOF_SKILL
---
name: ${name}
description: Smoke skill ${name}.
---

# ${name}

${body}
EOF_SKILL
  cat >"${fixture}/skills/${name}/scripts/run.sh" <<'EOF_SCRIPT'
#!/usr/bin/env bash
set -euo pipefail
echo ok
EOF_SCRIPT
  cat >"${fixture}/skills/${name}/notes.txt" <<EOF_NOTES
${body}
EOF_NOTES
  chmod 755 "${fixture}/skills/${name}/scripts/run.sh"
  chmod 640 "${fixture}/skills/${name}/notes.txt"
}

make_repo_local() {
  local fixture="$1"
  local name="$2"

  mkdir -p "${fixture}/.agents/skills"
  ln -s "../../skills/${name}" "${fixture}/.agents/skills/${name}"
}

create_fixture() {
  local fixture="$1"

  mkdir -p "${fixture}/skills" "${fixture}/scripts"
  cp -a "${repo_dir}/.ruby-version" "${fixture}/.ruby-version"
  cp -a "${repo_dir}/install.sh" "${fixture}/install.sh"
  cp -a "${repo_dir}/scripts/check-ruby-runtime.sh" "${fixture}/scripts/"
  cp -a "${repo_dir}/scripts/manage-global-learning.rb" "${repo_dir}/scripts/skill-scopes.rb" \
    "${repo_dir}/scripts/install-skills.rb" "${fixture}/scripts/"
  create_skill "${fixture}" alpha "alpha v1"
  create_skill "${fixture}" beta "beta v1"
  create_skill "${fixture}" skill-retro "skill-retro v1"
  mkdir -p "${fixture}/skills/skill-retro/assets"
  cp -a "${repo_dir}/skills/skill-retro/assets/global-agents-learning.md" \
    "${fixture}/skills/skill-retro/assets/"
  cp -a "${repo_dir}/skills/skill-retro/scripts/"*.rb \
    "${fixture}/skills/skill-retro/scripts/"
  create_skill "${fixture}" repo-only "repo-only v1" "${2:-repo}"
  if [[ "${2:-repo}" == repo ]]; then
    make_repo_local "${fixture}" repo-only
  fi
}

test_skill_scopes() {
  local fixture="${tmp_root}/scope-check" home="${tmp_root}/scope-check-home"
  local output="${tmp_root}/scope-check.out" table="${fixture}/skill-scopes.tsv"
  local link="${fixture}/.agents/skills/repo-only" option

  create_fixture "${fixture}"
  cp "${table}" "${table}.original"
  unlink "${link}"
  for option in --dry-run --check ''; do
    if HOME="${home}" CODEX_HOME="${home}/.codex" "${fixture}/install.sh" ${option:+"${option}"} >"${output}" 2>&1; then
      fail "missing discovery link accepted by ${option:-install}"
    fi
    assert_file_contains "${output}" "missing repo-only"
    [[ ! -e "${home}" ]] || fail "missing link changed the destination"
  done

  ln -s ../../skills/alpha "${link}"
  reject_scope "expected a relative symlink"
  unlink "${link}"
  make_repo_local "${fixture}" repo-only
  make_repo_local "${fixture}" alpha
  reject_scope "unexpected alpha"
  unlink "${fixture}/.agents/skills/alpha"
  printf 'alpha\tuser\n' >>"${table}"
  reject_scope "duplicate skill alpha"
  printf 'alpha\tunknown\n' >"${table}"
  reject_scope "expected a skill name"
  sed '/^alpha/d' "${table}.original" >"${table}"
  reject_scope "unexpected alpha"
  cp "${table}.original" "${table}"
  mv "${fixture}/skills/alpha" "${tmp_root}/missing-alpha"
  reject_scope "missing alpha"
}

reject_scope() {
  if HOME="${home}" CODEX_HOME="${home}/.codex" "${fixture}/install.sh" --dry-run >"${output}" 2>&1; then
    fail "accepted inconsistent scope: $1"
  fi
  assert_file_contains "${output}" "$1"
}

test_skill_scopes

test_install_signals() {
  local fake_bin="${tmp_root}/signal-bin"
  local signal_name expected_status signal_status fixture user_home signal_tmp output witness
  local real_cp

  real_cp="$(command -v cp)"
  mkdir -p "${fake_bin}"
  cat >"${fake_bin}/cp" <<'EOF_SIGNAL_CP'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == */manifest ]]; then
  [[ -d "${INSTALL_SIGNAL_LOCK}" && -f "$1" ]] || exit 23
  printf '%s\n' "${INSTALL_SIGNAL_NAME}" >"${INSTALL_SIGNAL_WITNESS}"
  if [[ "${INSTALL_SIGNAL_NAME}" != none ]]; then
    kill -s "${INSTALL_SIGNAL_NAME}" "${PPID}"
  fi
fi
exec "${INSTALL_SIGNAL_REAL_CP}" "$@"
EOF_SIGNAL_CP
  chmod 755 "${fake_bin}/cp"

  for signal_name in none HUP INT TERM; do
    case "${signal_name}" in
      none) expected_status=0 ;;
      HUP) expected_status=129 ;;
      INT) expected_status=130 ;;
      TERM) expected_status=143 ;;
    esac
    fixture="${tmp_root}/signal-${signal_name}-fixture"
    user_home="${tmp_root}/signal-${signal_name}-home"
    signal_tmp="${tmp_root}/signal-${signal_name}-tmp"
    output="${tmp_root}/signal-${signal_name}.out"
    witness="${tmp_root}/signal-${signal_name}.witness"
    create_fixture "${fixture}"
    mkdir -p "${signal_tmp}"

    # The validator backgrounds smoke suites; reset inherited ignored signals before exec.
    signal_status=0
    env PATH="${fake_bin}:${PATH}" HOME="${user_home}" CODEX_HOME="${user_home}/.codex" \
      TMPDIR="${signal_tmp}" INSTALL_SIGNAL_NAME="${signal_name}" \
      INSTALL_SIGNAL_REAL_CP="${real_cp}" INSTALL_SIGNAL_WITNESS="${witness}" \
      INSTALL_SIGNAL_LOCK="${user_home}/.agents/.codex-workflows-install.lock" \
      ruby -e '
        %w[HUP INT TERM].each { |name| Signal.trap(name, "DEFAULT") }
        exec(*ARGV)
      ' "${fixture}/install.sh" >"${output}" 2>&1 || signal_status=$?
    assert_file_contains "${witness}" "${signal_name}"
    [[ "${signal_status}" -eq "${expected_status}" ]] || \
      fail "${signal_name} install exited ${signal_status}, expected ${expected_status}"
    [[ ! -e "${user_home}/.agents/.codex-workflows-install.lock" ]] || \
      fail "${signal_name} install retained its lock"
    [[ -z "$(ls -A "${signal_tmp}")" ]] || fail "${signal_name} install leaked temporary files"
    if compgen -G "${user_home}/.agents/skills/.codex-workflows-install-stage.*" >/dev/null; then
      fail "${signal_name} install leaked its staging directory"
    fi

    if [[ "${signal_name}" == none ]]; then
      assert_file_contains "${output}" "Installed managed user-scoped skills"
      [[ -f "${user_home}/.codex/AGENTS.md" ]] || fail "control install omitted global instructions"
    else
      assert_file_not_contains "${output}" "Installed managed user-scoped skills"
      [[ ! -e "${user_home}/.codex/AGENTS.md" ]] || \
        fail "${signal_name} install wrote global instructions after termination"
    fi
  done
}

test_install_signals

test_name_inventory_failures() {
  local fake_bin="${tmp_root}/name-inventory-bin" output="${tmp_root}/name-inventory.out"
  local before names
  mkdir -p "${fake_bin}"
  cat >"${fake_bin}/sort" <<'EOF_SORT'
#!/usr/bin/env bash
set -euo pipefail
names="$("${REAL_SORT}" "$@")"
if [[ "${names}" == "${FAIL_NAMES}" ]]; then
  # Keep the repository-local link valid while dropping a managed skill.
  printf '%s\n' "${names}" | sed '/^beta$/d'
  echo 'injected name inventory failure' >&2
  exit 23
fi
printf '%s\n' "${names}"
EOF_SORT
  chmod 755 "${fake_bin}/sort"
  before="$(snapshot_tree "${user_home}")"
  names=$'alpha\nbeta\nskill-retro'
  if env PATH="${fake_bin}:${PATH}" HOME="${user_home}" CODEX_HOME="${codex_home}" \
    REAL_SORT="$(command -v sort)" FAIL_NAMES="${names}" \
    "${fixture}/install.sh" --dry-run >"${output}" 2>&1; then
    fail "installer accepted a failed name inventory"
  fi
  assert_file_contains "${output}" "injected name inventory failure"
  assert_file_contains "${output}" "could not enumerate"
  assert_file_not_contains "${output}" "Would remove"
  [[ "$(snapshot_tree "${user_home}")" == "${before}" ]] || fail "failed discovery changed the target"
}

assert_root_mismatch() {
  local expected="$1" before output="${tmp_root}/root-mismatch.out"
  shift
  before="$(snapshot_tree "${user_home}")"
  if HOME="${user_home}" CODEX_HOME="${codex_home}" \
    "${fixture}/install.sh" "$@" >"${output}" 2>&1; then
    fail "installer $* accepted a mismatched skill root"
  fi
  assert_file_contains "${output}" "${expected}"
  [[ "$(snapshot_tree "${user_home}")" == "${before}" ]] || fail "root mismatch changed the target home"
}

test_mode_failure() {
  local option="$1"
  local fake_bin="${tmp_root}/mode-fake-bin"
  local output="${tmp_root}/mode-failure.out"
  local before
  mkdir -p "${fake_bin}"
  cat >"${fake_bin}/stat" <<'EOF_STAT'
#!/usr/bin/env bash
case "${3:-}" in
  */alpha/SKILL.md) exit 23 ;;
esac
exec "${REAL_STAT}" "$@"
EOF_STAT
  chmod 755 "${fake_bin}/stat"
  before="$(snapshot_tree "${user_home}")"
  if env PATH="${fake_bin}:${PATH}" REAL_STAT="$(command -v stat)" \
    HOME="${user_home}" CODEX_HOME="${codex_home}" \
    "${fixture}/install.sh" "${option}" >"${output}" 2>&1; then
    fail "${option} treated failed mode lookups as equal"
  fi
  assert_file_contains "${output}" "alpha: could not read mode at SKILL.md"
  [[ "$(snapshot_tree "${user_home}")" == "${before}" ]] || fail "${option} changed the target home"
}

test_inventory_failures() {
  local fake_bin="${tmp_root}/inventory-fake-bin"
  local compare_tmp="${tmp_root}/inventory-tmp"
  local original_manifest="${tmp_root}/inventory-manifest"
  local output="${tmp_root}/inventory-failure.out"
  local injection_log="${tmp_root}/inventory-injections"
  local tree_state entry_mode failure_mode inject_source before after
  local args=()

  mkdir -p "${fake_bin}" "${compare_tmp}"
  cp -p "${manifest}" "${original_manifest}"
  cat >"${fake_bin}/find" <<'EOF_FIND'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == . ]] && \
  { [[ "${PWD}" == "${INVENTORY_TARGET}" ]] || \
    [[ "${INVENTORY_INJECT_SOURCE}" == 1 && "${PWD}" == "${INVENTORY_SOURCE}" ]]; }; then
  printf '%s\n' "${PWD}" >>"${INVENTORY_LOG}"
  if [[ "${INVENTORY_FAILURE}" == partial ]]; then
    printf '%s\n' ./SKILL.md
  fi
  echo 'injected inventory failure' >&2
  exit 23
fi
exec "${INVENTORY_REAL_FIND}" "$@"
EOF_FIND
  chmod 755 "${fake_bin}/find"

  for tree_state in equal unequal; do
    if [[ "${tree_state}" == unequal ]]; then
      printf '%s\n' 'unowned content to preserve' >"${agents_home}/skills/alpha/notes.txt"
    fi
    for entry_mode in check dry-run install; do
      cp -p "${original_manifest}" "${manifest}"
      args=()
      inject_source=1
      if [[ "${entry_mode}" == check ]]; then
        args=(--check)
      else
        sed '/^alpha$/d' "${original_manifest}" >"${manifest}"
        if [[ "${entry_mode}" == dry-run ]]; then
          args=(--dry-run)
        else
          # Exercise the installed-tree inventory during unowned classification.
          inject_source=0
        fi
      fi
      before="$(snapshot_tree "${user_home}")"
      for failure_mode in empty partial; do
        : >"${injection_log}"
        if env PATH="${fake_bin}:${PATH}" HOME="${user_home}" CODEX_HOME="${codex_home}" \
          TMPDIR="${compare_tmp}" INVENTORY_REAL_FIND="$(command -v find)" \
          INVENTORY_SOURCE="${fixture}/skills/alpha" \
          INVENTORY_TARGET="${agents_home}/skills/alpha" \
          INVENTORY_INJECT_SOURCE="${inject_source}" INVENTORY_FAILURE="${failure_mode}" \
          INVENTORY_LOG="${injection_log}" \
          "${fixture}/install.sh" ${args[@]+"${args[@]}"} >"${output}" 2>&1; then
          fail "${entry_mode} accepted ${failure_mode} inventory failure for ${tree_state} trees"
        fi
        [[ -s "${injection_log}" ]] || fail "inventory failure was not exercised"
        assert_file_contains "${output}" "injected inventory failure"
        assert_file_contains "${output}" "could not enumerate"
        assert_file_not_contains "${output}" "Managed user-scoped skills match"
        after="$(snapshot_tree "${user_home}")"
        [[ "${before}" == "${after}" ]] || \
          fail "${entry_mode} inventory failure changed target paths, content, modes, manifest, or instructions"
        [[ -z "$(ls -A "${compare_tmp}")" ]] || fail "inventory failure leaked temporary files"
      done
    done
  done
  cp -p "${original_manifest}" "${manifest}"
  cp -p "${fixture}/skills/alpha/notes.txt" "${agents_home}/skills/alpha/notes.txt"

  cat >"${fake_bin}/mktemp" <<'EOF_MKTEMP'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${2:-}" == */codex-workflows-compare.XXXXXX ]]; then
  echo 'injected comparison temporary-directory failure' >&2
  exit 23
fi
exec "${INVENTORY_REAL_MKTEMP}" "$@"
EOF_MKTEMP
  chmod 755 "${fake_bin}/mktemp"
  before="$(snapshot_tree "${user_home}")"
  if env PATH="${fake_bin}:${PATH}" HOME="${user_home}" CODEX_HOME="${codex_home}" \
    INVENTORY_REAL_FIND="$(command -v find)" INVENTORY_TARGET=unused INVENTORY_INJECT_SOURCE=0 \
    INVENTORY_REAL_MKTEMP="$(command -v mktemp)" \
    "${fixture}/install.sh" --check >"${output}" 2>&1; then
    fail "--check accepted comparison temporary-directory failure"
  fi
  assert_file_contains "${output}" "could not create comparison temporary directory"
  after="$(snapshot_tree "${user_home}")"
  [[ "${before}" == "${after}" ]] || fail "comparison setup failure changed the target home"
}

fixture="${tmp_root}/fixture"
user_home="${tmp_root}/user-home"
agents_home="${user_home}/.agents"
codex_home="${user_home}/.codex"
manifest="${agents_home}/codex-workflows-managed-skills.tsv"
create_fixture "${fixture}"

preflight_fixture="${tmp_root}/preflight-fixture"
preflight_user_home="${tmp_root}/preflight-user-home"
preflight_fake_bin="${tmp_root}/preflight-fake-bin"
create_fixture "${preflight_fixture}"
mkdir -p "${preflight_user_home}" "${preflight_fake_bin}"
printf '%s\n' preserve >"${preflight_user_home}/sentinel.txt"
cat >"${preflight_fake_bin}/ruby" <<'EOF_FAKE_RUBY'
#!/usr/bin/env bash
printf 'ruby\t0.0.0\t/fake/ruby\t%s\n' "${RBENV_VERSION:-}"
EOF_FAKE_RUBY
chmod 755 "${preflight_fake_bin}/ruby"
before_failed_preflight="$(snapshot_tree "${preflight_user_home}")"
if PATH="${preflight_fake_bin}:${PATH}" HOME="${preflight_user_home}" \
  CODEX_HOME="${preflight_user_home}/.codex" \
  "${preflight_fixture}/install.sh" >"${tmp_root}/failed-preflight.out" 2>&1; then
  fail "installer accepted a Ruby that violated the exact runtime contract"
fi
after_failed_preflight="$(snapshot_tree "${preflight_user_home}")"
[[ "${before_failed_preflight}" == "${after_failed_preflight}" ]] || \
  fail "failed Ruby preflight changed the target home"
assert_file_contains "${tmp_root}/failed-preflight.out" "expected Ruby 3.3.12, found 0.0.0"

mkdir -p "${agents_home}/skills/unrelated" "${agents_home}/skills/legacy-stale" "${agents_home}/skills/alpha"
cat >"${agents_home}/skills/unrelated/data.txt" <<'EOF_UNRELATED'
do not touch
EOF_UNRELATED
cat >"${agents_home}/skills/legacy-stale/data.txt" <<'EOF_STALE'
legacy unknown
EOF_STALE
cat >"${agents_home}/skills/alpha/old.txt" <<'EOF_OLD'
old alpha
EOF_OLD
chmod 700 "${agents_home}/skills/unrelated"
chmod 600 "${agents_home}/skills/unrelated/data.txt"

before_unowned_collision="$(snapshot_tree "${user_home}")"
if HOME="${user_home}" CODEX_HOME="${codex_home}" \
  "${fixture}/install.sh" --dry-run >"${tmp_root}/unowned-dry.out" 2>&1; then
  fail "installer dry-run accepted a differing unowned skill collision"
fi
after_unowned_collision="$(snapshot_tree "${user_home}")"
[[ "${before_unowned_collision}" == "${after_unowned_collision}" ]] || \
  fail "unowned collision dry-run changed the target home"
assert_file_contains "${tmp_root}/unowned-dry.out" "refusing to replace unowned user-scoped skill"

if HOME="${user_home}" CODEX_HOME="${codex_home}" \
  "${fixture}/install.sh" >"${tmp_root}/unowned-install.out" 2>&1; then
  fail "installer accepted a differing unowned skill collision"
fi
after_unowned_collision="$(snapshot_tree "${user_home}")"
[[ "${before_unowned_collision}" == "${after_unowned_collision}" ]] || \
  fail "unowned collision install changed the target home"
assert_file_contains "${tmp_root}/unowned-install.out" "source skill 'alpha' is absent from the prior managed manifest"

rm -rf "${agents_home}/skills/alpha"
cp -a "${fixture}/skills/alpha" "${agents_home}/skills/"
# Even an identical repository-local copy cannot be adopted into the user scope.
cp -a "${fixture}/skills/repo-only" "${agents_home}/skills/"
before_unowned_collision="$(snapshot_tree "${user_home}")"
for option in --dry-run ""; do
  if HOME="${user_home}" CODEX_HOME="${codex_home}" \
    "${fixture}/install.sh" ${option:+"${option}"} >"${tmp_root}/scope-collision.out" 2>&1; then
    fail "installer ${option} accepted an unowned repository-local duplicate"
  fi
  assert_file_contains "${tmp_root}/scope-collision.out" "repository-local skill also exists in the user scope: repo-only"
  [[ "$(snapshot_tree "${user_home}")" == "${before_unowned_collision}" ]] || \
    fail "installer ${option} changed the target home despite a repository-local duplicate"
done
rm -rf "${agents_home}/skills/repo-only"

# Identical contents do not authorize adopting a directory with different permissions.
chmod 755 "${fixture}/skills/alpha"
chmod 700 "${agents_home}/skills/alpha"
assert_root_mismatch "alpha: mode differs at ." --dry-run
assert_root_mismatch "alpha: mode differs at ."
chmod 755 "${agents_home}/skills/alpha"

HOME="${user_home}" CODEX_HOME="${codex_home}" \
  "${fixture}/install.sh" --dry-run >"${tmp_root}/identical-adoption.out"
assert_file_contains "${tmp_root}/identical-adoption.out" "Would adopt identical user-scoped skill: alpha"
test_mode_failure --dry-run

private_settings="${user_home}/.config/codex-workflows/resources.json"
mkdir -p "$(dirname "${private_settings}")"
printf '%s\n' '{"knowledge_root":"/example/guides"}' >"${private_settings}"
cp "${private_settings}" "${tmp_root}/settings.before"
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" >/dev/null
[[ -f "${manifest}" ]] || fail "first run did not write manifest"
assert_file_contains "${manifest}" "# codex-workflows-managed-skills v1"
assert_file_contains "${manifest}" "alpha"
assert_file_contains "${manifest}" "beta"
assert_file_not_contains "${manifest}" "repo-only"
[[ -f "${agents_home}/skills/alpha/SKILL.md" ]] || fail "first run did not adopt identical alpha"
[[ -f "${agents_home}/skills/beta/SKILL.md" ]] || fail "first run did not install beta"
[[ ! -e "${agents_home}/skills/repo-only" ]] || fail "first run installed a repository-local skill globally"
[[ -L "${fixture}/.agents/skills/repo-only" ]] || fail "repository-local skill is not a symlink"
[[ -f "${fixture}/.agents/skills/repo-only/SKILL.md" ]] || fail "repository-local skill symlink does not resolve"
[[ -f "${agents_home}/skills/legacy-stale/data.txt" ]] || fail "first run removed unknown legacy stale skill"
[[ "$(cat "${agents_home}/skills/unrelated/data.txt")" == "do not touch" ]] || fail "unrelated skill content changed"
assert_mode "${agents_home}/skills/unrelated" 700
assert_mode "${agents_home}/skills/unrelated/data.txt" 600
assert_mode "${agents_home}/skills/alpha/scripts/run.sh" 755
assert_mode "${agents_home}/skills/alpha/notes.txt" 640
assert_mode "${agents_home}/skills/skill-retro/scripts/retro-state.rb" 755
[[ -f "${codex_home}/AGENTS.md" ]] || fail "first run did not install global learning instructions"
assert_file_contains "${codex_home}/AGENTS.md" "<!-- codex-workflows:ambient-learning:start -->"
assert_file_contains "${codex_home}/AGENTS.md" "## Workflow observations"
assert_file_contains "${codex_home}/AGENTS.md" "<!-- codex-workflows:ambient-learning:end -->"
assert_mode "${codex_home}" 700
assert_mode "${codex_home}/AGENTS.md" 600

mkdir -p "${tmp_root}/installed-helper-conflict"
printf '%s\n' '0.0.0-unavailable' >"${tmp_root}/installed-helper-conflict/.ruby-version"
(
  cd "${tmp_root}/installed-helper-conflict"
  "${agents_home}/skills/skill-retro/scripts/retro-state.rb" --help >/dev/null
)

HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" --check >/dev/null
test_name_inventory_failures
test_inventory_failures
test_mode_failure --check
chmod 700 "${agents_home}/skills/alpha"
assert_root_mismatch "alpha: mode differs at ." --check
chmod 755 "${agents_home}/skills/alpha"
mv "${agents_home}/skills/alpha" "${tmp_root}/alpha-copy"
ln -s "${tmp_root}/alpha-copy" "${agents_home}/skills/alpha"
assert_root_mismatch "alpha: installed directory is a symlink" --check
unlink "${agents_home}/skills/alpha"
mv "${tmp_root}/alpha-copy" "${agents_home}/skills/alpha"
mkdir -p "${agents_home}/skills/repo-only"
if HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" --check >/dev/null 2>&1; then
  fail "--check did not detect a repository-local skill duplicated in the user scope"
fi
rm -rf "${agents_home}/skills/repo-only"
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" --check >/dev/null
before_idempotence="$(snapshot_tree "${user_home}")"
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" >/dev/null
after_idempotence="$(snapshot_tree "${user_home}")"
[[ "${before_idempotence}" == "${after_idempotence}" ]] || fail "second install changed paths, types, modes, or content"

create_skill "${fixture}" gamma "gamma v1"
mkdir -p "${agents_home}/skills/gamma"
printf '%s\n' "third-party gamma" >"${agents_home}/skills/gamma/SKILL.md"
before_unowned_collision="$(snapshot_tree "${user_home}")"
if HOME="${user_home}" CODEX_HOME="${codex_home}" \
  "${fixture}/install.sh" >"${tmp_root}/new-name-collision.out" 2>&1; then
  fail "installer replaced an unowned collision for a new source name"
fi
after_unowned_collision="$(snapshot_tree "${user_home}")"
[[ "${before_unowned_collision}" == "${after_unowned_collision}" ]] || \
  fail "new-name collision changed the target home"
assert_file_contains "${tmp_root}/new-name-collision.out" "source skill 'gamma' is absent from the prior managed manifest"
assert_file_not_contains "${manifest}" "gamma"

rm -rf "${agents_home}/skills/gamma"
cp -a "${fixture}/skills/gamma" "${agents_home}/skills/"
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" >/dev/null
assert_file_contains "${manifest}" "gamma"
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" --check >/dev/null
cmp "${tmp_root}/settings.before" "${private_settings}" || fail "install or update changed private settings"

legacy_learning_fixture="${tmp_root}/legacy-learning-fixture"
legacy_learning_user_home="${tmp_root}/legacy-learning-user-home"
legacy_learning_codex_home="${legacy_learning_user_home}/.codex"
create_fixture "${legacy_learning_fixture}"
mkdir -p "${legacy_learning_codex_home}"
cp "${legacy_learning_fixture}/skills/skill-retro/assets/global-agents-learning.md" \
  "${legacy_learning_codex_home}/AGENTS.md"
printf '%s\n' "Legacy unmanaged instructions." >>"${legacy_learning_codex_home}/AGENTS.md"
chmod 640 "${legacy_learning_codex_home}/AGENTS.md"
before_legacy_dry_run="$(snapshot_tree "${legacy_learning_codex_home}")"
HOME="${legacy_learning_user_home}" CODEX_HOME="${legacy_learning_codex_home}" \
  "${legacy_learning_fixture}/install.sh" --dry-run >"${tmp_root}/legacy-learning-dry.out"
after_legacy_dry_run="$(snapshot_tree "${legacy_learning_codex_home}")"
[[ "${before_legacy_dry_run}" == "${after_legacy_dry_run}" ]] || \
  fail "legacy global-learning dry-run changed Codex instructions"
assert_file_contains "${tmp_root}/legacy-learning-dry.out" \
  "Would adopt legacy canonical learning instructions"
HOME="${legacy_learning_user_home}" CODEX_HOME="${legacy_learning_codex_home}" \
  "${legacy_learning_fixture}/install.sh" >/dev/null
assert_file_contains "${legacy_learning_codex_home}/AGENTS.md" \
  "<!-- codex-workflows:ambient-learning:start -->"
assert_file_contains "${legacy_learning_codex_home}/AGENTS.md" "Legacy unmanaged instructions."
[[ "$(grep -Fc '## Workflow observations' "${legacy_learning_codex_home}/AGENTS.md")" == "1" ]] || \
  fail "legacy adoption duplicated canonical learning instructions"
assert_mode "${legacy_learning_codex_home}/AGENTS.md" 640
HOME="${legacy_learning_user_home}" CODEX_HOME="${legacy_learning_codex_home}" \
  "${legacy_learning_fixture}/install.sh" --check >/dev/null

premanaged_user_home="${tmp_root}/premanaged-user-home"
premanaged_codex_home="${premanaged_user_home}/.codex"
mkdir -p "${premanaged_codex_home}"
cp "${repo_dir}/scripts/fixtures/global-agents-learning-pre-managed.md" \
  "${premanaged_codex_home}/AGENTS.md"
HOME="${premanaged_user_home}" CODEX_HOME="${premanaged_codex_home}" \
  "${legacy_learning_fixture}/install.sh" --dry-run >"${tmp_root}/premanaged-dry.out"
assert_file_contains "${tmp_root}/premanaged-dry.out" \
  "Would adopt legacy canonical learning instructions"
HOME="${premanaged_user_home}" CODEX_HOME="${premanaged_codex_home}" \
  "${legacy_learning_fixture}/install.sh" >/dev/null
[[ "$(grep -Fc '## Workflow observations' "${premanaged_codex_home}/AGENTS.md")" == "1" ]] || \
  fail "pre-managed adoption duplicated canonical learning instructions"
if grep -Fq '## Workflow papercuts' "${premanaged_codex_home}/AGENTS.md"; then
  fail "pre-managed adoption retained the separate capture stream"
fi
assert_file_contains "${premanaged_codex_home}/AGENTS.md" \
  "sanitized new observation inbox records"
HOME="${premanaged_user_home}" CODEX_HOME="${premanaged_codex_home}" \
  "${legacy_learning_fixture}/install.sh" --check >/dev/null

printf '\nManaged fixture update.\n' >>"${fixture}/skills/skill-retro/assets/global-agents-learning.md"
if HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" --check >/dev/null 2>&1; then
  fail "--check did not detect stale global learning instructions"
fi
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" >/dev/null
assert_file_contains "${codex_home}/AGENTS.md" "Managed fixture update."
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" --check >/dev/null

printf '%s\n' "Base unmanaged instructions." >>"${codex_home}/AGENTS.md"
chmod 640 "${codex_home}/AGENTS.md"
printf '%s\n' "Override unmanaged instructions." >"${codex_home}/AGENTS.override.md"
chmod 644 "${codex_home}/AGENTS.override.md"
before_override_dry_run="$(snapshot_tree "${codex_home}")"
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" --dry-run >"${tmp_root}/override-dry.out"
after_override_dry_run="$(snapshot_tree "${codex_home}")"
[[ "${before_override_dry_run}" == "${after_override_dry_run}" ]] || fail "override dry-run changed Codex instructions"
assert_file_contains "${tmp_root}/override-dry.out" "Would prepend global learning instructions"
assert_file_contains "${tmp_root}/override-dry.out" "Would remove the managed block from inactive instruction file"
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" >/dev/null
assert_file_contains "${codex_home}/AGENTS.override.md" "<!-- codex-workflows:ambient-learning:start -->"
assert_file_contains "${codex_home}/AGENTS.override.md" "Override unmanaged instructions."
assert_file_contains "${codex_home}/AGENTS.md" "Base unmanaged instructions."
assert_file_not_contains "${codex_home}/AGENTS.md" "codex-workflows:ambient-learning"
assert_mode "${codex_home}/AGENTS.md" 640
assert_mode "${codex_home}/AGENTS.override.md" 644
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" --check >/dev/null

echo "drift" >>"${agents_home}/skills/alpha/SKILL.md"
if HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" --check >/dev/null 2>&1; then
  fail "--check did not detect managed content drift"
fi
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" >/dev/null
chmod 600 "${agents_home}/skills/alpha/scripts/run.sh"
if HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" --check >/dev/null 2>&1; then
  fail "--check did not detect managed mode drift"
fi
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" >/dev/null

duplicate_fixture="${tmp_root}/duplicate-fixture"
duplicate_user_home="${tmp_root}/duplicate-user-home"
duplicate_codex_home="${duplicate_user_home}/.codex"
create_fixture "${duplicate_fixture}"
HOME="${duplicate_user_home}" CODEX_HOME="${duplicate_codex_home}" "${duplicate_fixture}/install.sh" >/dev/null
cat >>"${duplicate_codex_home}/AGENTS.md" <<'EOF_DUPLICATE'
<!-- codex-workflows:ambient-learning:start -->
<!-- codex-workflows:ambient-learning:end -->
EOF_DUPLICATE
before_duplicate_failure="$(snapshot_tree "${duplicate_user_home}")"
if HOME="${duplicate_user_home}" CODEX_HOME="${duplicate_codex_home}" \
  "${duplicate_fixture}/install.sh" >"${tmp_root}/duplicate.out" 2>&1; then
  fail "installer accepted duplicate managed markers"
fi
after_duplicate_failure="$(snapshot_tree "${duplicate_user_home}")"
[[ "${before_duplicate_failure}" == "${after_duplicate_failure}" ]] || fail "duplicate-marker failure changed the installation"
assert_file_contains "${tmp_root}/duplicate.out" "malformed or duplicate managed markers"

malformed_fixture="${tmp_root}/malformed-fixture"
malformed_user_home="${tmp_root}/malformed-user-home"
malformed_codex_home="${malformed_user_home}/.codex"
create_fixture "${malformed_fixture}"
mkdir -p "${malformed_codex_home}"
printf '%s\n' "<!-- codex-workflows:ambient-learning:start -->" >"${malformed_codex_home}/AGENTS.md"
before_malformed_failure="$(snapshot_tree "${malformed_user_home}")"
if HOME="${malformed_user_home}" CODEX_HOME="${malformed_codex_home}" \
  "${malformed_fixture}/install.sh" >"${tmp_root}/malformed.out" 2>&1; then
  fail "installer accepted unpaired managed markers"
fi
after_malformed_failure="$(snapshot_tree "${malformed_user_home}")"
[[ "${before_malformed_failure}" == "${after_malformed_failure}" ]] || fail "malformed-marker failure changed the installation"
assert_file_contains "${tmp_root}/malformed.out" "malformed or duplicate managed markers"

remove_beta() {
  rm -rf "$1/skills/beta"
  sed '/^beta/d' "$1/skill-scopes.tsv" >"$1/scopes"
  mv "$1/scopes" "$1/skill-scopes.tsv"
}

remove_beta "${fixture}"
HOME="${user_home}" CODEX_HOME="${codex_home}" "${fixture}/install.sh" >/dev/null
[[ ! -e "${agents_home}/skills/beta" ]] || fail "stale managed skill beta was not removed"
[[ -f "${agents_home}/skills/legacy-stale/data.txt" ]] || fail "upgrade removed unrelated legacy stale skill"
if grep -F "beta" "${manifest}" >/dev/null; then
  fail "manifest still lists removed managed skill beta"
fi

scope_fixture="${tmp_root}/scope-fixture"
scope_user_home="${tmp_root}/scope-user-home"
scope_agents_home="${scope_user_home}/.agents"
scope_manifest="${scope_agents_home}/codex-workflows-managed-skills.tsv"
create_fixture "${scope_fixture}" user
HOME="${scope_user_home}" CODEX_HOME="${scope_user_home}/.codex" "${scope_fixture}/install.sh" >/dev/null
[[ -f "${scope_agents_home}/skills/repo-only/SKILL.md" ]] || fail "scope fixture did not create the old global copy"
assert_file_contains "${scope_manifest}" "repo-only"
sed '/^repo-only/s/user$/repo/' "${scope_fixture}/skill-scopes.tsv" >"${scope_fixture}/scopes"
mv "${scope_fixture}/scopes" "${scope_fixture}/skill-scopes.tsv"
make_repo_local "${scope_fixture}" repo-only
HOME="${scope_user_home}" CODEX_HOME="${scope_user_home}/.codex" "${scope_fixture}/install.sh" --dry-run >"${tmp_root}/scope-dry.out"
assert_file_contains "${tmp_root}/scope-dry.out" "Would use repository-local skill link: repo-only"
assert_file_contains "${tmp_root}/scope-dry.out" "Would remove stale managed skill: repo-only"
HOME="${scope_user_home}" CODEX_HOME="${scope_user_home}/.codex" "${scope_fixture}/install.sh" >/dev/null
[[ ! -e "${scope_agents_home}/skills/repo-only" ]] || fail "scope migration retained the old global copy"
assert_file_not_contains "${scope_manifest}" "repo-only"
[[ -f "${scope_fixture}/.agents/skills/repo-only/SKILL.md" ]] || fail "scope migration broke the repository-local skill"
HOME="${scope_user_home}" CODEX_HOME="${scope_user_home}/.codex" "${scope_fixture}/install.sh" --check >/dev/null

lock_user_home="${tmp_root}/lock-user-home"
lock_agents_home="${lock_user_home}/.agents"
create_fixture "${tmp_root}/lock-fixture"
mkdir -p "${lock_agents_home}/.codex-workflows-install.lock"
printf '%s\n' "12345" >"${lock_agents_home}/.codex-workflows-install.lock/pid"
printf '%s\n' "smoke-host" >"${lock_agents_home}/.codex-workflows-install.lock/hostname"
printf '%s\n' "2026-01-02T03:04:05Z" >"${lock_agents_home}/.codex-workflows-install.lock/created_at"
if HOME="${lock_user_home}" CODEX_HOME="${lock_user_home}/.codex" "${tmp_root}/lock-fixture/install.sh" >"${tmp_root}/lock.out" 2>&1; then
  fail "installer succeeded despite existing lock"
fi
assert_file_contains "${tmp_root}/lock.out" "pid: 12345"
assert_file_contains "${tmp_root}/lock.out" "hostname: smoke-host"
assert_file_contains "${tmp_root}/lock.out" "created_at: 2026-01-02T03:04:05Z"
[[ -d "${lock_agents_home}/.codex-workflows-install.lock" ]] || fail "installer removed a lock it did not acquire"

denied_user_home="${tmp_root}/denied-lock-user-home"
denied_agents_home="${denied_user_home}/.agents"
create_fixture "${tmp_root}/denied-lock-fixture"
mkdir -p "${denied_agents_home}"
chmod 500 "${denied_agents_home}"
if HOME="${denied_user_home}" CODEX_HOME="${denied_user_home}/.codex" "${tmp_root}/denied-lock-fixture/install.sh" >"${tmp_root}/denied-lock.out" 2>&1; then
  chmod 700 "${denied_agents_home}"
  fail "installer succeeded despite denied lock creation"
fi
chmod 700 "${denied_agents_home}"
assert_file_contains "${tmp_root}/denied-lock.out" "could not create install lock directory"
assert_file_contains "${tmp_root}/denied-lock.out" "Check write permission and filesystem availability"
assert_file_not_contains "${tmp_root}/denied-lock.out" "another install appears"
[[ ! -e "${denied_agents_home}/.codex-workflows-install.lock" ]] || fail "denied lock fixture created a lock"

test_manifest_after_lock() {
  local fixture="${tmp_root}/manifest-lock-fixture"
  local other_fixture="${tmp_root}/manifest-lock-other-fixture"
  local user_home="${tmp_root}/manifest-lock-home"
  local fake_bin="${tmp_root}/manifest-lock-bin"
  local witness="${tmp_root}/manifest-lock.witness"
  local agents_home="${user_home}/.agents"

  create_fixture "${fixture}"
  create_fixture "${other_fixture}"
  HOME="${user_home}" CODEX_HOME="${user_home}/.codex" "${fixture}/install.sh" >/dev/null
  create_skill "${other_fixture}" gamma "installed by the other checkout"
  mkdir -p "${fake_bin}"
  cat >"${fake_bin}/mkdir" <<'EOF_MKDIR'
#!/usr/bin/env bash
set -euo pipefail
if [[ "$#" -eq 1 && "$1" == "${INSTALL_TEST_LOCK}" ]]; then
  # Finish the other install before this caller acquires the lock.
  PATH="${INSTALL_TEST_ORIGINAL_PATH}" "${INSTALL_TEST_OTHER_INSTALLER}" >/dev/null
  printf '%s\n' 'other install finished' >"${INSTALL_TEST_WITNESS}"
fi
exec "${INSTALL_TEST_REAL_MKDIR}" "$@"
EOF_MKDIR
  chmod 755 "${fake_bin}/mkdir"

  env PATH="${fake_bin}:${PATH}" HOME="${user_home}" CODEX_HOME="${user_home}/.codex" \
    INSTALL_TEST_LOCK="${agents_home}/.codex-workflows-install.lock" \
    INSTALL_TEST_ORIGINAL_PATH="${PATH}" INSTALL_TEST_REAL_MKDIR="$(command -v mkdir)" \
    INSTALL_TEST_OTHER_INSTALLER="${other_fixture}/install.sh" INSTALL_TEST_WITNESS="${witness}" \
    "${fixture}/install.sh" >/dev/null
  assert_file_contains "${witness}" "other install finished"
  [[ ! -e "${agents_home}/skills/gamma" ]] || fail "stale manifest orphaned the other install's gamma"
  assert_file_not_contains "${agents_home}/codex-workflows-managed-skills.tsv" "gamma"
  HOME="${user_home}" CODEX_HOME="${user_home}/.codex" "${fixture}/install.sh" --check >/dev/null
}

test_partial_new_skill_copy() {
  local fixture="${tmp_root}/partial-copy-fixture"
  local user_home="${tmp_root}/partial-copy-home"
  local fake_bin="${tmp_root}/partial-copy-bin"
  local target_dir="${user_home}/.agents/skills"
  local output="${tmp_root}/partial-copy.out"
  local before

  create_fixture "${fixture}"
  HOME="${user_home}" CODEX_HOME="${user_home}/.codex" "${fixture}/install.sh" >/dev/null
  create_skill "${fixture}" gamma "a newly managed skill"
  before="$(snapshot_tree "${user_home}")"
  mkdir -p "${fake_bin}"
  cat >"${fake_bin}/cp" <<'EOF_PARTIAL_CP'
#!/usr/bin/env bash
set -euo pipefail
if [[ "$#" -eq 3 && "$1" == -a && "$2" == */gamma && "$3" == "${INSTALL_TEST_TARGET}/"* ]]; then
  mkdir -p "${3%/}/gamma"
  "${INSTALL_TEST_REAL_CP}" "$2/SKILL.md" "${3%/}/gamma/"
  echo 'injected partial skill copy' >&2
  exit 23
fi
exec "${INSTALL_TEST_REAL_CP}" "$@"
EOF_PARTIAL_CP
  chmod 755 "${fake_bin}/cp"

  if env PATH="${fake_bin}:${PATH}" HOME="${user_home}" CODEX_HOME="${user_home}/.codex" \
    INSTALL_TEST_REAL_CP="$(command -v cp)" INSTALL_TEST_TARGET="${target_dir}" \
    "${fixture}/install.sh" >"${output}" 2>&1; then
    fail "install succeeded despite partial new skill copy"
  fi
  assert_file_contains "${output}" "injected partial skill copy"
  [[ "$(snapshot_tree "${user_home}")" == "${before}" ]] || \
    fail "partial new skill copy changed the installed runtime"
  HOME="${user_home}" CODEX_HOME="${user_home}/.codex" "${fixture}/install.sh" >/dev/null
  HOME="${user_home}" CODEX_HOME="${user_home}/.codex" "${fixture}/install.sh" --check >/dev/null
  assert_file_contains "${user_home}/.agents/codex-workflows-managed-skills.tsv" "gamma"
}

test_manifest_after_lock
test_partial_new_skill_copy

partial_fixture="${tmp_root}/partial-fixture"
partial_user_home="${tmp_root}/partial-user-home"
partial_agents_home="${partial_user_home}/.agents"
create_fixture "${partial_fixture}"
remove_beta "${partial_fixture}"
HOME="${partial_user_home}" CODEX_HOME="${partial_user_home}/.codex" "${partial_fixture}/install.sh" >/dev/null
old_manifest="$(cat "${partial_agents_home}/codex-workflows-managed-skills.tsv")"
create_skill "${partial_fixture}" gamma "gamma v1"
printf '\nalpha v2\n' >>"${partial_fixture}/skills/alpha/SKILL.md"
if CODEX_WORKFLOWS_INSTALL_FAIL_AFTER_REPLACE=1 HOME="${partial_user_home}" CODEX_HOME="${partial_user_home}/.codex" "${partial_fixture}/install.sh" >"${tmp_root}/partial.out" 2>&1; then
  fail "simulated partial install unexpectedly succeeded"
fi
assert_file_contains "${tmp_root}/partial.out" "runtime may be partially updated"
[[ "$(cat "${partial_agents_home}/codex-workflows-managed-skills.tsv")" == "${old_manifest}" ]] || fail "partial failure changed old manifest"
if HOME="${partial_user_home}" CODEX_HOME="${partial_user_home}/.codex" "${partial_fixture}/install.sh" --check >/dev/null 2>&1; then
  fail "--check passed after simulated partial replacement"
fi
HOME="${partial_user_home}" CODEX_HOME="${partial_user_home}/.codex" "${partial_fixture}/install.sh" >/dev/null
HOME="${partial_user_home}" CODEX_HOME="${partial_user_home}/.codex" "${partial_fixture}/install.sh" --check >/dev/null
assert_file_contains "${partial_agents_home}/codex-workflows-managed-skills.tsv" "gamma"

dry_user_home="${tmp_root}/dry-user-home"
create_fixture "${tmp_root}/dry-fixture"
HOME="${dry_user_home}" CODEX_HOME="${dry_user_home}/.codex" "${tmp_root}/dry-fixture/install.sh" --dry-run >"${tmp_root}/dry.out"
[[ ! -e "${dry_user_home}/.agents/skills" ]] || fail "--dry-run created target skills directory"
[[ ! -e "${dry_user_home}/.agents/codex-workflows-managed-skills.tsv" ]] || fail "--dry-run created manifest"
[[ ! -e "${dry_user_home}/.codex" ]] || fail "--dry-run created the Codex home"
assert_file_contains "${tmp_root}/dry.out" "Would create first managed-skill manifest"
assert_file_contains "${tmp_root}/dry.out" "Would create global learning instructions"

migration_fixture="${tmp_root}/migration-fixture"
migration_user_home="${tmp_root}/migration-user-home"
migration_agents_home="${migration_user_home}/.agents"
migration_codex_home="${migration_user_home}/custom-codex"
create_fixture "${migration_fixture}"
mkdir -p \
  "${migration_codex_home}/skills/alpha" \
  "${migration_codex_home}/skills/beta" \
  "${migration_codex_home}/skills/unrelated"
cat >"${migration_codex_home}/codex-workflows-managed-skills.tsv" <<'EOF_MANIFEST'
# codex-workflows-managed-skills v1
alpha
beta
EOF_MANIFEST
printf '%s\n' "old alpha" >"${migration_codex_home}/skills/alpha/old.txt"
printf '%s\n' "old beta" >"${migration_codex_home}/skills/beta/old.txt"
printf '%s\n' "preserve" >"${migration_codex_home}/skills/unrelated/data.txt"

HOME="${migration_user_home}" CODEX_HOME="${migration_codex_home}" "${migration_fixture}/install.sh" --dry-run >"${tmp_root}/migration-dry.out"
assert_file_contains "${tmp_root}/migration-dry.out" "Would migrate legacy managed skills"
[[ -f "${migration_codex_home}/skills/alpha/old.txt" ]] || fail "migration dry-run changed a legacy managed skill"
HOME="${migration_user_home}" CODEX_HOME="${migration_codex_home}" "${migration_fixture}/install.sh" >/dev/null
[[ -f "${migration_agents_home}/skills/alpha/SKILL.md" ]] || fail "migration did not install alpha in the user skill directory"
[[ -f "${migration_agents_home}/skills/beta/SKILL.md" ]] || fail "migration did not install beta in the user skill directory"
[[ ! -e "${migration_codex_home}/skills/alpha" ]] || fail "migration retained legacy managed alpha"
[[ ! -e "${migration_codex_home}/skills/beta" ]] || fail "migration retained legacy managed beta"
[[ -f "${migration_codex_home}/skills/unrelated/data.txt" ]] || fail "migration removed an unrelated legacy skill"
[[ ! -e "${migration_codex_home}/codex-workflows-managed-skills.tsv" ]] || fail "migration retained the legacy manifest"
HOME="${migration_user_home}" CODEX_HOME="${migration_codex_home}" "${migration_fixture}/install.sh" --check >/dev/null

# A shared home has a single live manifest, even on the first install.
alias_home="${tmp_root}/alias-home"
alias_agents="${alias_home}/.agents"
mkdir -p "${alias_home}"
ln -s .agents "${alias_home}/linked"
for alias_codex in "${alias_agents}" "${alias_agents}/" "${alias_home}/linked"; do
  HOME="${alias_home}" CODEX_HOME="${alias_codex}" "${migration_fixture}/install.sh" >"${tmp_root}/alias.out"
  assert_file_not_contains "${tmp_root}/alias.out" "Migrated legacy"
  HOME="${alias_home}" CODEX_HOME="${alias_codex}" "${migration_fixture}/install.sh" --check >/dev/null
  HOME="${alias_home}" CODEX_HOME="${alias_codex}" "${migration_fixture}/install.sh" --dry-run >"${tmp_root}/alias.out"
  assert_file_not_contains "${tmp_root}/alias.out" "Would migrate legacy"
done

# With distinct homes, legacy cleanup must never touch the live installation.
assert_overlap_refused() {
  if HOME="${alias_home}" CODEX_HOME="${alias_legacy}" "${migration_fixture}/install.sh" "$@" \
    >"${tmp_root}/alias.out" 2>&1; then
    fail "accepted overlapping installations in ${1:-install}"
  fi
  assert_file_contains "${tmp_root}/alias.out" "refusing legacy migration"
}

alias_legacy="${alias_home}/legacy"
mkdir "${alias_legacy}"
ln -s "${alias_agents}/skills" "${alias_legacy}/skills"
cp "${alias_agents}/codex-workflows-managed-skills.tsv" "${alias_legacy}/"
printf '%s\n' "preserve" >"${alias_agents}/skills/alpha/local.txt"
alias_before="$(snapshot_tree "${alias_home}")"
assert_overlap_refused --check
assert_overlap_refused --dry-run
assert_overlap_refused
[[ "$(snapshot_tree "${alias_home}")" == "${alias_before}" ]] || fail "overlap changed the installation"

alias_legacy="${alias_home}/linked-manifest"
mkdir "${alias_legacy}"
ln "${alias_agents}/codex-workflows-managed-skills.tsv" "${alias_legacy}/"
assert_overlap_refused

echo "Installer smoke tests passed."
