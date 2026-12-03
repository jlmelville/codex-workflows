#!/usr/bin/env bash
set -euo pipefail

if [[ ! -f DESCRIPTION ]]; then
  # Keep Git's diagnostic and exit status outside a worktree.
  git rev-parse --show-toplevel >/dev/null
  echo "audit-generated-r-files.sh: run from an R package root with DESCRIPTION" >&2
  exit 2
fi

git status --short --untracked-files=all -- \
  R/RcppExports.R src/RcppExports.cpp \
  R/cpp11.R src/cpp11.cpp \
  NAMESPACE 'man/*.Rd' docs
