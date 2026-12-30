#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

run_skill_index_smoke() {
  local fixture="${tmp_root}/list-skills"
  local fixture_script="${fixture}/scripts/list-skills.rb"
  local fixture_error="${fixture}/error"
  local fixture_catalog="${fixture}/catalog"

  ruby "${repo_dir}/scripts/list-skills.rb" --help >/dev/null
  ruby "${repo_dir}/scripts/list-skills.rb" >/dev/null
  ruby "${repo_dir}/scripts/list-skills.rb" --markdown >/dev/null
  ruby "${repo_dir}/scripts/list-skills.rb" --catalog >/dev/null
  assert_usage_error \
    "list-skills-invalid-option" \
    "list-skills.rb: invalid option: --bogus" \
    ruby "${repo_dir}/scripts/list-skills.rb" --bogus
  assert_usage_error \
    "list-skills-extra-argument" \
    "list-skills.rb: unexpected argument: extra" \
    ruby "${repo_dir}/scripts/list-skills.rb" extra

  mkdir -p \
    "${fixture}/scripts" \
    "${fixture}/skills/example/agents" \
    "${fixture}/skills/example/assets" \
    "${fixture}/skills/example/references" \
    "${fixture}/skills/example/scripts/nested/__pycache__"
  cp "${repo_dir}/scripts/"{list-skills,skill-metadata,skill-scopes}.rb "${fixture}/scripts/"
  printf 'example\tuser\n' >"${fixture}/skill-scopes.tsv"
  cat >"${fixture}/skills/example/SKILL.md" <<'EOF_SKILL_INDEX'
---
name: example
description: Exercise skill index catalogue and metadata errors.
---

# Example
EOF_SKILL_INDEX
  cat >"${fixture}/skills/example/agents/openai.yaml" <<'EOF_SKILL_INDEX_AGENTS'
interface:
  display_name: "Example Skill"
  short_description: "Exercise capability discovery"
  default_prompt: "Use $example to inspect a tiny fixture."
EOF_SKILL_INDEX_AGENTS
  touch \
    "${fixture}/skills/example/assets/example.txt" \
    "${fixture}/skills/example/references/example.md" \
    "${fixture}/skills/example/scripts/nested/example.py" \
    "${fixture}/skills/example/scripts/nested/__pycache__/example.cpython-310.pyc" \
    "${fixture}/skills/example/scripts/nested/__pycache__/cache-marker" \
    "${fixture}/skills/example/scripts/example.pyc"
  ruby "${fixture_script}" --catalog >"${fixture_catalog}"
  grep -Fq "Example Skill (\$example)" "${fixture_catalog}"
  grep -Fq 'Does: Exercise capability discovery' "${fixture_catalog}"
  grep -Fq 'Use when: Exercise skill index catalogue and metadata errors.' "${fixture_catalog}"
  grep -Fq "Try: Use \$example to inspect a tiny fixture." "${fixture_catalog}"
  grep -Fq 'Includes: 1 script, 1 reference, 1 asset' "${fixture_catalog}"
  if grep -Fq 'Run from the codex-workflows checkout.' "${fixture_catalog}"; then
    echo "skill index marked a user-scoped skill as repository-only" >&2
    return 1
  fi
  mkdir -p "${fixture}/.agents/skills"
  printf 'example\trepo\n' >"${fixture}/skill-scopes.tsv"
  if ruby "${fixture_script}" --catalog >"${fixture_catalog}" 2>"${fixture_error}"; then
    echo "catalogue accepted a missing repository-only link" >&2
    return 1
  fi
  grep -Fq "missing example" "${fixture_error}"
  ln -s ../../skills/example "${fixture}/.agents/skills/example"
  ruby "${fixture_script}" --catalog >"${fixture_catalog}"
  grep -Fq 'Run from the codex-workflows checkout.' "${fixture_catalog}"

  sed 's/example to/example-extra to/' "${fixture}/skills/example/agents/openai.yaml" >"${fixture}/wrong.yaml"
  mv "${fixture}/wrong.yaml" "${fixture}/skills/example/agents/openai.yaml"
  ruby "${fixture_script}" --tsv >"${fixture_catalog}"
  [[ "$(tail -n 1 "${fixture_catalog}" | cut -f6)" == false ]] || fail_assertion

  cat >"${fixture}/skills/example/agents/openai.yaml" <<'EOF_SKILL_INDEX_AGENTS'
interface: []
EOF_SKILL_INDEX_AGENTS
  if ruby "${fixture_script}" >/dev/null 2>"${fixture_error}"; then
    echo "skill index accepted a non-mapping interface" >&2
    return 1
  fi
  if ! grep -Fq "interface must be a YAML mapping" "${fixture_error}" ||
    grep -Eq "NoMethodError|TypeError|Psych::" "${fixture_error}"; then
    cat "${fixture_error}" >&2
    echo "skill index did not normalize a metadata shape error" >&2
    return 1
  fi
}

run_skill_metadata_smoke() {
  local script="${repo_dir}/scripts/validate-skill-metadata.rb"
  local fixture="${tmp_root}/skill-metadata"
  local agents="${fixture}/skills/example/agents/openai.yaml"
  local scripts="${fixture}/skills/example/scripts"
  local stderr_file="${fixture}/metadata.stderr"
  local skill="${fixture}/skills/example/SKILL.md"
  local reader

  mkdir -p "${fixture}/skills/example/agents" "${scripts}"
  cat >"${fixture}/skills/example/SKILL.md" <<'EOF_SKILL'
---
name: example
description: Validate metadata fixture behavior.
---

# Example

Use `scripts/referenced.rb` for the public helper.
EOF_SKILL
  cat >"${agents}" <<'EOF_AGENTS'
interface:
  display_name: "Example"
  short_description: "Validate a metadata fixture"
  default_prompt: "Use ($example) to exercise metadata validation."
EOF_AGENTS
  printf '%s\n' '# referenced helper' >"${scripts}/referenced.rb"

  ruby "${script}" "${fixture}" >/dev/null
  mkdir -p "${fixture}/scripts"
  printf 'example\tuser\n' >"${fixture}/skill-scopes.tsv"
  cp "${repo_dir}/scripts/"{skill-metadata,skill-scopes,validate-skill-metadata,list-skills,audit-skill-drift}.rb \
    "${fixture}/scripts/"
  cp "${repo_dir}/scripts/"audit-skill-drift-*-baseline.tsv "${fixture}/scripts/"
  mv "${skill}" "${fixture}/valid.md"
  { echo "Maintenance note"; cat "${fixture}/valid.md"; } >"${skill}"
  for reader in validate-skill-metadata list-skills audit-skill-drift; do
    if ruby "${fixture}/scripts/${reader}.rb" >/dev/null 2>"${stderr_file}"; then
      echo "${reader} accepted text before the opening frontmatter delimiter" >&2
      return 1
    fi
    grep -Fq 'SKILL.md: missing or malformed YAML frontmatter' "${stderr_file}"
  done
  head -n 3 "${fixture}/valid.md" >"${skill}"
  if ruby "${script}" "${fixture}" >/dev/null 2>"${stderr_file}"; then
    echo "skill metadata validator accepted an unterminated header" >&2
    return 1
  fi
  grep -Fq 'SKILL.md: missing or malformed YAML frontmatter' "${stderr_file}"
  mv "${fixture}/valid.md" "${skill}"

  printf '%s\n' '# orphaned helper' >"${scripts}/orphaned.rb"
  if ruby "${script}" "${fixture}" >/dev/null 2>"${stderr_file}"; then
    echo "skill metadata validator should reject an undiscoverable bundled script" >&2
    return 1
  fi
  grep -Fq \
    'bundled script is not discoverable from owning Markdown: scripts/orphaned.rb' \
    "${stderr_file}"
  printf '%s\n' \
    '# codex-workflows: internal-skill-script: invoked only by the public helper' \
    >"${scripts}/orphaned.rb"
  ruby "${script}" "${fixture}" >/dev/null

  mv "${agents}" "${agents}.missing"
  if ruby "${script}" "${fixture}" >/dev/null 2>&1; then
    echo "skill metadata validator should require agents/openai.yaml" >&2
    return 1
  fi

  sed 's/example)/example-extra)/' "${agents}.missing" >"${agents}"
  if ruby "${script}" "${fixture}" >/dev/null 2>"${stderr_file}"; then
    echo "skill metadata validator accepted a longer skill name" >&2
    return 1
  fi
  grep -Fq "interface.default_prompt should mention \$example" "${stderr_file}"
}

run_markdown_reference_smoke() {
  local script="${repo_dir}/scripts/validate-markdown-references.rb"
  local fixture="${tmp_root}/markdown-references"
  local stderr_file="${tmp_root}/markdown-references.stderr"
  local command_status

  mkdir -p "${fixture}/docs" "${fixture}/skills/example"
  cat >"${fixture}/README.md" <<'EOF_MARKDOWN_README'
# Root Heading

[Same-file heading](#root-heading)
[Cross-file heading](docs/target.md#target-heading)
EOF_MARKDOWN_README
  printf '%s\n' '# Repository Instructions' >"${fixture}/AGENTS.md"
  printf '%s\n' '# Target Heading' >"${fixture}/docs/target.md"
  printf '%s\n' '# Example Skill' >"${fixture}/skills/example/SKILL.md"

  "${script}" --help >/dev/null
  assert_usage_error \
    "markdown-reference-unknown-option" \
    "unknown option: --bogus" \
    "${script}" --bogus
  "${script}" "${fixture}"

  printf '%s\n' '[Broken fragment](target.md#missing-heading)' \
    >"${fixture}/docs/broken.md"
  if "${script}" "${fixture}" >/dev/null 2>"${stderr_file}"; then
    echo "validate-markdown-references.rb should reject a missing fragment" >&2
    return 1
  else
    command_status=$?
  fi
  [[ "${command_status}" -eq 1 ]] || fail_assertion
  grep -Fq \
    'docs/broken.md: markdown link fragment not found: target.md#missing-heading' \
    "${stderr_file}"
}

run_ci_tool_parity_smoke() {
  local fixture="${tmp_root}/ci-tool-parity"
  local script="${fixture}/scripts/check-ci-tool-parity.sh"
  local system_bin="${fixture}/system-bin"
  local stale_venv_bin="${fixture}/.venv/bin"
  local output="${fixture}/output"

  mkdir -p "${fixture}/scripts" "${fixture}/.github/workflows" "${system_bin}" "${stale_venv_bin}"
  cp "${repo_dir}/scripts/check-ci-tool-parity.sh" "${script}"
  cat >"${fixture}/.github/workflows/validate.yml" <<'EOF_PARITY_WORKFLOW'
env:
  ACTIONLINT_VERSION: v1.7.12
EOF_PARITY_WORKFLOW
  cat >"${fixture}/.github/requirements.txt" <<'EOF_PARITY_REQUIREMENTS'
zizmor==1.29.0
EOF_PARITY_REQUIREMENTS
  cat >"${system_bin}/actionlint" <<'EOF_PARITY_ACTIONLINT'
#!/usr/bin/env bash
echo "1.7.12"
EOF_PARITY_ACTIONLINT
  cat >"${system_bin}/zizmor" <<'EOF_PARITY_ZIZMOR'
#!/usr/bin/env bash
echo "zizmor 1.29.0"
EOF_PARITY_ZIZMOR
  cat >"${stale_venv_bin}/actionlint" <<'EOF_PARITY_STALE_ACTIONLINT'
#!/usr/bin/env bash
echo "0.0.0"
EOF_PARITY_STALE_ACTIONLINT
  cat >"${stale_venv_bin}/zizmor" <<'EOF_PARITY_STALE_ZIZMOR'
#!/usr/bin/env bash
echo "zizmor 0.0.0"
EOF_PARITY_STALE_ZIZMOR
  chmod +x "${script}" "${system_bin}/actionlint" "${system_bin}/zizmor" \
    "${stale_venv_bin}/actionlint" "${stale_venv_bin}/zizmor"

  PATH="${system_bin}:/usr/bin:/bin" "${script}" --strict >"${output}"
  grep -Fq "actionlint 1.7.12 matches CI (${system_bin}/actionlint)" "${output}"
  grep -Fq "zizmor 1.29.0 matches CI (${system_bin}/zizmor)" "${output}"

  PATH="${system_bin}:/usr/bin:/bin" "${script}" --strict --quiet >"${output}"
  [[ ! -s "${output}" ]] || fail_assertion

  if PATH="${stale_venv_bin}:/usr/bin:/bin" \
    "${script}" --strict --quiet >"${output}" 2>&1; then
    echo "quiet CI tool parity should preserve mismatch failure" >&2
    return 1
  fi
  grep -Fq "actionlint 0.0.0 is installed at ${stale_venv_bin}/actionlint" "${output}"
  grep -Fq "zizmor 0.0.0 is installed at ${stale_venv_bin}/zizmor" "${output}"
}

require_command python3
python3 "${repo_dir}/scripts/test-inspection-audits.py"
run_skill_index_smoke
run_skill_metadata_smoke
run_markdown_reference_smoke
run_ci_tool_parity_smoke
