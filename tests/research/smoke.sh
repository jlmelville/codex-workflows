#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

run_project_path_smoke() (
  local script="${repo_dir}/skills/planning-workflow/scripts/project-path.py"
  local root="${tmp_root}/knowledge" repo="${tmp_root}/checkout"
  local origin resolved
  export XDG_CONFIG_HOME="${tmp_root}/config" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  mkdir -p "${root}" "${XDG_CONFIG_HOME}/codex-workflows"
  printf '{"knowledge_root":"%s"}\n' "${root}" >"${XDG_CONFIG_HOME}/codex-workflows/resources.json"
  git init -q "${repo}"
  cd "${repo}"
  for origin in git@github.com:Example/Package.git \
    https://github.com/Example/Package.git https://www.github.com/Example/Package.git; do
    git config --local remote.origin.url "${origin}"
    resolved="$(python3 "${script}")" || return 1
    if [[ "${resolved}" != "${root}/projects/example/package" ]]; then
      echo "project-path.py resolved ${origin} to the wrong project" >&2
      return 1
    fi
  done
  git remote set-url origin https://www.github.com.invalid/Example/Package.git
  if python3 "${script}" 2>error; then
    echo "project-path.py accepted an unrelated host" >&2
    return 1
  fi
  grep -Fq 'Unknown origin' error
  git config --local codex-workflows.project custom/key
  [[ "$(python3 "${script}")" == "${root}/projects/custom/key" ]] || return 1
  [[ ! -e "${root}/projects" ]] || return 1

  cp -R "${XDG_CONFIG_HOME}" config
  if XDG_CONFIG_HOME=config python3 "${script}" 2>error; then
    echo "project-path.py read checkout-relative settings" >&2
    return 1
  fi
  grep -Fq XDG_CONFIG_HOME error
  mkdir "${root}/projects"
  mkdir "${root}/.git"
  if python3 "${script}" 2>error; then
    echo "project-path.py accepted a .git marker above the project" >&2
    return 1
  fi
  grep -Fq "${root}/.git" error
  rmdir "${root}/.git"
  touch "${root}/projects/custom"
  if python3 "${script}" 2>error; then
    echo "project-path.py accepted a file as a parent directory" >&2
    return 1
  fi
  grep -Fq 'occupied by a file' error
)

require_command python3
run_project_path_smoke
python3 "${repo_dir}/scripts/test-handoffs.py"
python3 "${repo_dir}/scripts/test-research-inbox.py"
python3 "${repo_dir}/scripts/test-rotation.py"
