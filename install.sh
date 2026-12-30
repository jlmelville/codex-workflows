#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
agents_home="${HOME}/.agents"
codex_home="${CODEX_HOME:-${HOME}/.codex}"
source_dir="${repo_dir}/skills"
target_dir="${agents_home}/skills"
repo_skill_dir="${repo_dir}/.agents/skills"
manifest_path="${agents_home}/codex-workflows-managed-skills.tsv"
legacy_target_dir="${codex_home}/skills"
legacy_manifest_path="${codex_home}/codex-workflows-managed-skills.tsv"
skill_helper="${repo_dir}/scripts/install-skills.rb"
global_learning_helper="${repo_dir}/scripts/manage-global-learning.rb"
global_learning_asset="${source_dir}/skill-retro/assets/global-agents-learning.md"
ruby_policy_checker="${repo_dir}/scripts/check-ruby-runtime.sh"
ruby_version_file="${repo_dir}/.ruby-version"
manifest_version="# codex-workflows-managed-skills v1"
lock_dir="${agents_home}/.codex-workflows-install.lock"
mode="install"
lock_acquired=0
lock_token=""
stage_root=""
status=0

usage() {
  cat <<'EOF'
Usage: ./install.sh [--check | --dry-run]

Sync new or changed user skills into $HOME/.agents/skills and manage
the canonical global learning instructions in the active Codex instruction
file. skill-scopes.tsv declares each scope. Repository-local skills require
matching relative links in .agents/skills.

When a managed manifest exists in the legacy Codex-home location, a normal
install migrates only the skills named by that manifest and preserves all
unrelated installed skills.

A user-scoped skill absent from the prior manifest adopts an existing directory
only when it exactly matches source. A differing target or any unowned global
copy of a repository-local skill stops the install before runtime changes.

Options:
  --check    Validate skill scopes, manifests, modes, and global instructions.
  --dry-run  Report planned skill and global-instruction changes.
  --help     Show this help.
EOF
}

die() {
  echo "install.sh: $*" >&2
  exit 1
}

run_ruby_preflight() {
  [[ -x "${ruby_policy_checker}" ]] || \
    die "Ruby policy checker is missing or not executable: ${ruby_policy_checker}"
  if ! "${ruby_policy_checker}"; then
    die "Ruby runtime preflight failed before installation changes"
  fi
  IFS= read -r required_ruby_version <"${ruby_version_file}" || \
    die "could not read canonical Ruby version: ${ruby_version_file}"
  export RBENV_VERSION="${required_ruby_version}"
}

cleanup() {
  if [[ -n "${stage_root}" && -d "${stage_root}" ]]; then
    rm -rf "${stage_root}"
  fi

  if [[ "${lock_acquired}" -eq 1 && -n "${lock_token}" && -d "${lock_dir}" ]]; then
    if [[ -f "${lock_dir}/owner" ]] && [[ "$(cat "${lock_dir}/owner" 2>/dev/null || true)" == "${lock_token}" ]]; then
      rm -f "${lock_dir}/pid" "${lock_dir}/hostname" "${lock_dir}/created_at" "${lock_dir}/owner"
      rmdir "${lock_dir}" 2>/dev/null || true
    fi
  fi
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

while (($# > 0)); do
  case "$1" in
    --check)
      [[ "${mode}" == "install" ]] || die "--check cannot be combined with another mode"
      mode="check"
      ;;
    --dry-run)
      [[ "${mode}" == "install" ]] || die "--dry-run cannot be combined with another mode"
      mode="dry-run"
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1"
      ;;
  esac
  shift
done

run_ruby_preflight

host_name() {
  hostname 2>/dev/null || uname -n
}

now_utc() {
  date -u '+%Y-%m-%dT%H:%M:%SZ'
}

manifest_names() {
  local path="$1"

  [[ -f "${path}" ]] || return 0
  while IFS= read -r line || [[ -n "${line}" ]]; do
    [[ -z "${line}" || "${line}" == \#* ]] && continue
    printf '%s\n' "${line}"
  done <"${path}" | LC_ALL=C sort
}

read_old_manifest_names() {
  local name inventory
  inventory="$(manifest_names "${manifest_path}")" || die "could not enumerate managed skills"
  old_manifest_names=()
  while IFS= read -r name; do
    [[ -n "${name}" ]] || continue
    old_manifest_names+=("${name}")
  done <<<"${inventory}"
}

read_legacy_manifest_names() {
  local name inventory
  legacy_manifest_names=()
  # A missing tree (including a dangling link) has nothing to remove.
  [[ "${migrate_legacy}" == 1 && -d "${legacy_target_dir}" ]] || return 0

  inventory="$(manifest_names "${legacy_manifest_path}")" || die "could not enumerate legacy managed skills"
  while IFS= read -r name; do
    [[ -n "${name}" ]] || continue
    legacy_manifest_names+=("${name}")
  done <<<"${inventory}"
}

validate_manifest_file() {
  local path="$1"
  local line

  [[ -f "${path}" ]] || return 0
  IFS= read -r line <"${path}" || die "${path}: empty manifest"
  [[ "${line}" == "${manifest_version}" ]] || die "${path}: unsupported manifest version"

  while IFS= read -r line || [[ -n "${line}" ]]; do
    [[ -z "${line}" || "${line}" == \#* ]] && continue
    case "${line}" in
      */*|.*|*" "*|*"	"*)
        die "${path}: invalid skill name in manifest: ${line}"
        ;;
    esac
  done <"${path}"
}

validate_manifests() {
  validate_manifest_file "${manifest_path}"
  # Decide before writing the new manifest, which may itself appear at the legacy path.
  migrate_legacy=0
  if [[ ! -f "${legacy_manifest_path}" || "${codex_home}" -ef "${agents_home}" ]]; then
    return 0
  fi
  if [[ "${legacy_target_dir}" -ef "${target_dir}" || "${legacy_manifest_path}" -ef "${manifest_path}" ]]; then
    die "refusing legacy migration: distinct homes share the managed skills directory or manifest. Separate the paths before installing."
  fi
  validate_manifest_file "${legacy_manifest_path}"
  migrate_legacy=1
}

manage_global_learning() {
  local learning_mode="$1"

  "${global_learning_helper}" "${learning_mode}" \
    --asset "${global_learning_asset}" \
    --codex-home "${codex_home}"
}

# Capture a complete plan before interpreting any action. Preview and apply
# read the same inventory, but only apply runs inside the installation lock.
plan_install() {
  local action name
  validate_manifests
  read_old_manifest_names
  read_legacy_manifest_names
  plan="$("${skill_helper}" plan "${target_dir}" ${old_manifest_names[@]+"${old_manifest_names[@]}"})" || exit 1
  source_names=()
  publish_names=()
  stale_names=()
  update_manifest=0
  [[ -f "${manifest_path}" ]] || update_manifest=1
  while IFS=$'\t' read -r action name; do
    case "${action}" in
      install|replace) publish_names+=("${name}") ;;
      adopt|keep) ;;
      repo) continue ;;
      remove) stale_names+=("${name}"); continue ;;
      manifest) update_manifest=1; continue ;;
      *) die "invalid installation plan" ;;
    esac
    source_names+=("${name}")
  done <<<"${plan}"
}

write_manifest() {
  local output="$1"
  local name

  {
    printf '%s\n' "${manifest_version}"
    if ((${#source_names[@]} > 0)); then
      for name in "${source_names[@]}"; do
        printf '%s\n' "${name}"
      done
    fi
  } >"${output}"
}

stage_source() {
  local name
  if ((${#publish_names[@]} == 0 && update_manifest == 0)); then
    return 0
  fi

  # Verify every copy on the destination filesystem before changing any live tree.
  mkdir -p "${target_dir}"
  stage_root="$(mktemp -d "${target_dir}/.codex-workflows-install-stage.XXXXXX")"
  if ((${#publish_names[@]} > 0)); then
    mkdir "${stage_root}/skills"
    for name in "${publish_names[@]}"; do
      cp -a "${source_dir}/${name}" "${stage_root}/skills/"
    done
    "${skill_helper}" verify-stage "${stage_root}/skills" "${publish_names[@]}"
  fi
  if ((update_manifest)); then
    write_manifest "${stage_root}/manifest"
  fi
}

report_lock_owner() {
  echo "install.sh: another install appears to hold ${lock_dir}" >&2
  if [[ -f "${lock_dir}/pid" ]]; then
    echo "  pid: $(cat "${lock_dir}/pid" 2>/dev/null || true)" >&2
  fi
  if [[ -f "${lock_dir}/hostname" ]]; then
    echo "  hostname: $(cat "${lock_dir}/hostname" 2>/dev/null || true)" >&2
  fi
  if [[ -f "${lock_dir}/created_at" ]]; then
    echo "  created_at: $(cat "${lock_dir}/created_at" 2>/dev/null || true)" >&2
  fi
  echo "Remove the lock directory only after confirming no installer is running." >&2
}

report_lock_creation_failure() {
  echo "install.sh: could not create install lock directory ${lock_dir}" >&2
  if [[ -e "${lock_dir}" || -L "${lock_dir}" ]]; then
    echo "A non-directory path already exists at the lock location." >&2
  else
    echo "Check write permission and filesystem availability for ${agents_home}." >&2
  fi
}

acquire_lock() {
  mkdir -p "${agents_home}"
  lock_token="pid=$$ host=$(host_name) created_at=$(now_utc)"
  if ! mkdir "${lock_dir}" 2>/dev/null; then
    if [[ -d "${lock_dir}" ]]; then
      report_lock_owner
    else
      report_lock_creation_failure
    fi
    exit 1
  fi
  lock_acquired=1
  printf '%s\n' "$$" >"${lock_dir}/pid"
  host_name >"${lock_dir}/hostname"
  now_utc >"${lock_dir}/created_at"
  printf '%s\n' "${lock_token}" >"${lock_dir}/owner"
}

check_install() {
  validate_manifests
  if [[ "${migrate_legacy}" == 1 ]]; then
    echo "install.sh: legacy managed-skill manifest remains: ${legacy_manifest_path}" >&2
    echo "install.sh: run ./install.sh to migrate managed skills into ${target_dir}" >&2
    status=1
  fi
  if [[ ! -f "${manifest_path}" ]]; then
    echo "install.sh: missing managed-skill manifest: ${manifest_path}" >&2
    status=1
  fi

  # Inspect the live trees and active instructions afresh, even on a repeat install.
  read_old_manifest_names
  "${skill_helper}" check "${target_dir}" ${old_manifest_names[@]+"${old_manifest_names[@]}"} || status=1
  manage_global_learning check || status=1
  if [[ "${status}" -eq 0 ]]; then
    echo "Managed user-scoped skills match ${source_dir} in ${target_dir}"
    echo "Repository-local skill links are valid in ${repo_skill_dir}"
  fi
  return "${status}"
}

dry_run_install() {
  local action name
  plan_install
  if [[ ! -f "${manifest_path}" ]]; then
    echo "Would create first managed-skill manifest at ${manifest_path}"
    echo "Would claim only absent or identical user-scoped skill names; unrelated installed skills would be preserved."
  elif ((update_manifest)); then
    echo "Would update managed-skill manifest at ${manifest_path}"
  fi
  while IFS=$'\t' read -r action name; do
    case "${action}" in
      install|replace) echo "Would ${action} managed skill: ${name}" ;;
      keep) echo "Would keep unchanged managed skill: ${name}" ;;
      adopt) echo "Would adopt identical user-scoped skill: ${name}" ;;
      repo) echo "Would use repository-local skill link: ${name}" ;;
      remove) echo "Would remove stale managed skill: ${name}" ;;
    esac
  done <<<"${plan}"

  if [[ "${migrate_legacy}" == 1 ]]; then
    echo "Would migrate legacy managed skills from ${legacy_target_dir}"
    if ((${#legacy_manifest_names[@]} > 0)); then
      for name in "${legacy_manifest_names[@]}"; do
        if [[ -e "${legacy_target_dir}/${name}" ]]; then
          echo "Would remove legacy managed skill after migration: ${name}"
        fi
      done
    fi
    echo "Would remove legacy managed-skill manifest: ${legacy_manifest_path}"
  fi

  manage_global_learning dry-run
}

install_skills() {
  local name replaced_count=0 fail_after="${CODEX_WORKFLOWS_INSTALL_FAIL_AFTER_REPLACE:-}"

  "${skill_helper}" scopes
  manage_global_learning dry-run >/dev/null
  acquire_lock
  plan_install
  stage_source

  if ((${#stale_names[@]} > 0)); then
    for name in "${stale_names[@]}"; do
      rm -rf "${target_dir:?}/${name}"
    done
  fi
  if ((${#publish_names[@]} > 0)); then
    for name in "${publish_names[@]}"; do
      rm -rf "${target_dir:?}/${name}"
      mv "${stage_root}/skills/${name}" "${target_dir}/"
      replaced_count=$((replaced_count + 1))
      if [[ -n "${fail_after}" && "${replaced_count}" -ge "${fail_after}" ]]; then
        echo "install.sh: simulated failure after replacing ${replaced_count} skill(s)" >&2
        echo "install.sh: runtime may be partially updated; old manifest was retained. Rerun ./install.sh to recover." >&2
        exit 1
      fi
    done
  fi

  if ((update_manifest)); then
    cp "${stage_root}/manifest" "${manifest_path}"
  fi

  if [[ "${migrate_legacy}" == 1 ]]; then
    if ((${#legacy_manifest_names[@]} > 0)); then
      for name in "${legacy_manifest_names[@]}"; do
        rm -rf "${legacy_target_dir:?}/${name}"
      done
    fi
    rm -f "${legacy_manifest_path}"
    echo "Migrated legacy managed skills out of ${legacy_target_dir}"
  fi

  if ! manage_global_learning install; then
    echo "install.sh: managed skills were updated, but global learning instructions were not." >&2
    echo "install.sh: resolve the reported instruction-file issue and rerun ./install.sh." >&2
    exit 1
  fi

  echo "Installed managed user-scoped skills from ${source_dir} to ${target_dir}"
  echo "Published ${replaced_count} skill(s). Repository-local links are valid in ${repo_skill_dir}"
}

[[ -x "${global_learning_helper}" ]] || die "global learning helper is missing or not executable: ${global_learning_helper}"
[[ -f "${global_learning_asset}" ]] || die "global learning asset not found: ${global_learning_asset}"

case "${mode}" in
  check)
    check_install
    ;;
  dry-run)
    dry_run_install
    ;;
  install)
    install_skills
    ;;
esac
