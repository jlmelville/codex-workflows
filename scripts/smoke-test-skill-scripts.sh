#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Name each required suite so a missing file fails validation.
for suite in github r-performance r-architecture research datasets r-docs \
  r-package validation learning planning; do
  "${repo_dir}/tests/${suite}/smoke.sh" || {
    status=$?
    echo "Skill smoke suite failed: ${suite}" >&2
    exit "${status}"
  }
done

echo "Skill script smoke tests passed."
