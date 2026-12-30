#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

run_checkout_index_regressions() {
  require_command python3
  require_command git
  python3 "${repo_dir}/scripts/test-checkout-index-preservation.py"
  python3 "${repo_dir}/scripts/test-checkout-state.py"
}

run_audit_actions_smoke() {
  local script="${repo_dir}/skills/github-actions-hardening/scripts/audit-actions.sh"
  local workflow_dir="${tmp_root}/audit-actions-commented-only"
  local fake_bin="${tmp_root}/audit-actions-fake-bin"
  local uvx_fake_bin="${tmp_root}/audit-actions-uvx-fake-bin"
  local output

  mkdir -p "${workflow_dir}" "${fake_bin}" "${uvx_fake_bin}"
  cat >"${workflow_dir}/commented.yml" <<'EOF_COMMENTED_WORKFLOW'
name: commented
jobs:
  test:
    steps:
      # - uses: actions/checkout@v4
      # - uses: actions/checkout@0123456789abcdef0123456789abcdef01234567
      - run: echo ok
EOF_COMMENTED_WORKFLOW
  cat >"${fake_bin}/actionlint" <<'EOF_FAKE_ACTIONLINT'
#!/usr/bin/env bash
set -euo pipefail
exit 0
EOF_FAKE_ACTIONLINT
  cat >"${fake_bin}/zizmor" <<'EOF_FAKE_ZIZMOR'
#!/usr/bin/env bash
set -euo pipefail
exit 0
EOF_FAKE_ZIZMOR
  chmod +x "${fake_bin}/actionlint" "${fake_bin}/zizmor"

  PATH="${fake_bin}:${PATH}" "${script}" "${workflow_dir}" >/dev/null
  output="$(PATH="${fake_bin}:${PATH}" "${script}" --quiet "${workflow_dir}")"
  [[ "${output}" == "GitHub Actions audit completed." ]] || fail_assertion

  if "${script}" --bogus "${workflow_dir}" >/dev/null 2>&1; then
    echo "audit-actions.sh should reject an unknown option" >&2
    return 1
  fi

  cat >"${uvx_fake_bin}/actionlint" <<'EOF_FAKE_ACTIONLINT'
#!/usr/bin/env bash
set -euo pipefail
exit 0
EOF_FAKE_ACTIONLINT
  cat >"${uvx_fake_bin}/uvx" <<'EOF_FAKE_UVX'
#!/usr/bin/env bash
set -euo pipefail

filtered_args=()
for arg in "$@"; do
  case "${arg}" in
    --quiet | --no-progress) ;;
    *) filtered_args+=("${arg}") ;;
  esac
done
set -- "${filtered_args[@]}"

case "${FAKE_UVX_MODE:-}" in
  launcher)
    exit 1
    ;;
  findings)
    if [[ "${1:-}" == "zizmor" && "${2:-}" == "--version" ]]; then
      echo "zizmor 1.0.0"
      exit 0
    fi
    echo "warning[audit]: representative analyzer finding" >&2
    exit 1
    ;;
  *)
    echo "unexpected fake uvx mode" >&2
    exit 2
    ;;
esac
EOF_FAKE_UVX
  chmod +x "${uvx_fake_bin}/actionlint" "${uvx_fake_bin}/uvx"

  if ! output="$(
    PATH="${uvx_fake_bin}:/usr/bin:/bin" CI=false FAKE_UVX_MODE=launcher \
      "${script}" --quiet "${workflow_dir}" 2>&1
  )"; then
    printf '%s\n' "${output}" >&2
    echo "audit-actions.sh should tolerate an empty uvx launcher failure outside CI" >&2
    return 1
  fi
  grep -Fq 'uvx could not execute zizmor' <<<"${output}"
  if grep -Fq 'zizmor reported issues' <<<"${output}"; then
    echo "audit-actions.sh should not label an empty uvx launcher failure as a zizmor finding" >&2
    return 1
  fi

  if output="$(
    PATH="${uvx_fake_bin}:/usr/bin:/bin" CI=true FAKE_UVX_MODE=launcher \
      "${script}" --quiet "${workflow_dir}" 2>&1
  )"; then
    echo "audit-actions.sh should reject an empty uvx launcher failure in CI" >&2
    return 1
  fi
  grep -Fq 'uvx could not execute zizmor' <<<"${output}"
  grep -Fq 'zizmor execution is required to succeed in CI' <<<"${output}"

  if output="$(
    PATH="${uvx_fake_bin}:/usr/bin:/bin" FAKE_UVX_MODE=findings \
      "${script}" --quiet "${workflow_dir}" 2>&1
  )"; then
    echo "audit-actions.sh should fail when zizmor reports findings" >&2
    return 1
  fi
  grep -Fq 'representative analyzer finding' <<<"${output}"
  grep -Fq 'zizmor reported issues' <<<"${output}"
}

run_action_tag_comment_smoke() {
  local script="${repo_dir}/skills/github-actions-hardening/scripts/check-action-tag-comments.sh"
  local sha="0123456789abcdef0123456789abcdef01234567"
  local workflow_dir="${tmp_root}/action-tags"
  local verify_dir="${tmp_root}/action-tags-verify"
  local fake_bin="${tmp_root}/fake-git-bin"
  local peeled_sha="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  local output

  "${script}" --quiet --require-sha --require-inline-tag "${repo_dir}/.github/workflows"
  mkdir -p "${workflow_dir}"

  cat >"${workflow_dir}/inline.yml" <<EOF_INLINE
name: inline
jobs:
  test:
    steps:
      - uses: actions/checkout@${sha} # v4.1.2
EOF_INLINE
  "${script}" --require-tag "${workflow_dir}" >/dev/null
  "${script}" --quiet --require-inline-tag "${workflow_dir}/inline.yml"
  output="$("${script}" --quiet --require-tag "${workflow_dir}/inline.yml")"
  [[ -z "${output}" ]] || fail_assertion

  if "${script}" --require-tag "${workflow_dir}/missing.yml" >/dev/null 2>&1; then
    echo "an invalid explicit workflow target should fail" >&2
    return 1
  fi

  local no_workflow_dir="${tmp_root}/action-tags-no-default"
  mkdir -p "${no_workflow_dir}"
  (cd "${no_workflow_dir}" && "${script}" --require-tag >/dev/null 2>&1)

  cat >"${workflow_dir}/preceding.yml" <<EOF_PRECEDING
name: preceding
jobs:
  test:
    steps:
      - name: Checkout
        # Pinned to actions/checkout v4.
        uses: actions/checkout@${sha}
EOF_PRECEDING
  "${script}" --require-tag "${workflow_dir}" >/dev/null
  if "${script}" --quiet --require-inline-tag "${workflow_dir}/preceding.yml" >/dev/null 2>&1; then
    echo "an above-line tag should fail inline verification" >&2
    return 1
  fi

  cat >"${workflow_dir}/nested.yml" <<EOF_NESTED
name: nested
jobs:
  test:
    steps:
      - name: Setup R
        # Pinned to r-lib/actions/setup-r v2.
        uses: r-lib/actions/setup-r@${sha}
EOF_NESTED
  if ! output="$("${script}" --require-tag "${workflow_dir}")"; then
    echo "nested action path smoke test failed unexpectedly" >&2
    return 1
  fi
  if [[ "${output}" != *"r-lib/actions/setup-r@${sha}"* ]]; then
    echo "nested action path was not reported by check-action-tag-comments.sh" >&2
    return 1
  fi

  cat >"${workflow_dir}/reason-comment.yml" <<EOF_REASON
name: reason-comment
jobs:
  test:
    steps:
      - name: Checkout
        # Pinned to a full-length SHA for immutability.
        uses: actions/checkout@${sha}
EOF_REASON
  "${script}" --require-comment "${workflow_dir}" >/dev/null
  if "${script}" --require-tag "${workflow_dir}" >/dev/null 2>&1; then
    echo "tag-required mode should fail on reason-only comments" >&2
    return 1
  fi

  mkdir -p "${verify_dir}" "${fake_bin}"
  cat >"${fake_bin}/git" <<'EOF_GIT'
#!/usr/bin/env bash
set -euo pipefail

if [[ "$1" != "ls-remote" ]]; then
  echo "unexpected git command: $*" >&2
  exit 1
fi
if [[ "$3" != "https://github.com/r-lib/actions.git" ]]; then
  echo "nested action should resolve against r-lib/actions, got: $3" >&2
  exit 1
fi

printf '%s\trefs/tags/v1\n' "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
printf '%s\trefs/tags/v1^{}\n' "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
EOF_GIT
  chmod +x "${fake_bin}/git"
  cat >"${verify_dir}/annotated.yml" <<EOF_ANNOTATED
name: annotated
jobs:
  test:
    steps:
      - name: Setup R
        uses: r-lib/actions/setup-r@${peeled_sha} # v1
EOF_ANNOTATED
  PATH="${fake_bin}:${PATH}" "${script}" --require-inline-tag --verify-remote "${verify_dir}" >/dev/null

  cat >"${workflow_dir}/missing-comment.yml" <<EOF_MISSING
name: missing-comment
jobs:
  test:
    steps:
      - uses: actions/checkout@${sha}
EOF_MISSING
  if "${script}" --require-comment "${workflow_dir}" >/dev/null 2>&1; then
    echo "comment-required mode should fail when a pin has no nearby comment" >&2
    return 1
  fi

  local commented_only_dir="${tmp_root}/action-tags-commented-only"
  mkdir -p "${commented_only_dir}"
  cat >"${commented_only_dir}/commented.yml" <<EOF_COMMENTED
name: commented
jobs:
  test:
    steps:
      # - uses: actions/checkout@${sha}
      - run: echo ok
EOF_COMMENTED
  "${script}" --require-tag "${commented_only_dir}" >/dev/null
}

run_checkout_index_regressions
"${repo_dir}/skills/github-actions-hardening/scripts/check-action-tag-comments.sh" --help >/dev/null
run_audit_actions_smoke
run_action_tag_comment_smoke
