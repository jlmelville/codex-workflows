#!/usr/bin/env bash
set -euo pipefail

git status --short --untracked-files=all -- \
  R/RcppExports.R src/RcppExports.cpp \
  R/cpp11.R src/cpp11.cpp \
  NAMESPACE 'man/*.Rd' docs
