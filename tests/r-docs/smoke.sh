#!/usr/bin/env bash
set -euo pipefail

# shellcheck source=tests/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/../common.sh"

run_roxygen_smoke() {
  local script="${repo_dir}/skills/r-docs-pkgdown/scripts/audit-roxygen-markdown.sh"
  local pkg_dir="${tmp_root}/roxygen-pkg"
  local idempotence_dir="${tmp_root}/roxygen-idempotence"
  local fake_bin="${tmp_root}/fake-rscript-bin"

  require_command Rscript
  require_command git
  require_command rg
  mkdir -p "${pkg_dir}/R" "${pkg_dir}/man"
  cat >"${pkg_dir}/DESCRIPTION" <<'EOF_DESCRIPTION'
Package: tiny
Version: 0.0.0
Title: Tiny Package
Description: Tiny package.
License: MIT
Encoding: UTF-8
Roxygen: list(markdown = TRUE)
EOF_DESCRIPTION
  cat >"${pkg_dir}/R/tiny.R" <<'EOF_R'
#' Tiny
#'
#' A tiny function.
#' @return The number 1.
#' @export
tiny <- function() 1
EOF_R
  cat >"${pkg_dir}/man/tiny.Rd" <<'EOF_RD'
\name{tiny}
\alias{tiny}
\title{Tiny}
\usage{tiny()}
\description{Tiny.}
\value{The number 1.}
\keyword{internal}
EOF_RD

  "${script}" --help >/dev/null
  (
    cd "${pkg_dir}"
    "${script}" \
      --check-description \
      --md-overrides \
      --raw-rd \
      --odd-backticks \
      --check-rd >/dev/null

    printf '%s\n' 'Config/roxygen2/markdown: false' >>DESCRIPTION
    if "${script}" --check-description >check.log 2>&1; then
      echo "Config/roxygen2/markdown: false should override the enabled legacy option." >&2
      exit 1
    fi
    grep -Fq 'DESCRIPTION does not enable Roxygen markdown' check.log

    printf '%s\n' 'Roxygen: list(r6 = FALSE,' '    markdown = TRUE)' >DESCRIPTION
    "${script}" --check-description >/dev/null
    printf '%s\n' 'Config/roxygen2/markdown: true' >DESCRIPTION
    "${script}" --check-description >/dev/null

    printf '%s\n' 'Roxygen: list(markdown = file.create("evaluated"))' >DESCRIPTION
    if "${script}" --check-description >check.log 2>&1; then
      echo "A computed Markdown flag should require inspection." >&2
      exit 1
    fi
    grep -Fq 'Cannot determine the Roxygen markdown option' check.log
    [[ ! -e evaluated ]] || fail_assertion
  )

  mkdir -p "${idempotence_dir}/man" "${fake_bin}"
  cat >"${idempotence_dir}/DESCRIPTION" <<'EOF_IDEMPOTENCE_DESCRIPTION'
Package: tiny
Version: 0.0.0
Title: Tiny Package
Description: Tiny package.
License: MIT
Encoding: UTF-8
EOF_IDEMPOTENCE_DESCRIPTION
  cat >"${idempotence_dir}/man/tiny.Rd" <<'EOF_IDEMPOTENCE_RD'
\name{tiny}
\title{Tiny}
EOF_IDEMPOTENCE_RD
  cat >"${fake_bin}/Rscript" <<'EOF_FAKE_RSCRIPT'
#!/usr/bin/env bash
set -euo pipefail

if [[ "$1" == "--vanilla" && "$2" == "-e" ]]; then
  cat >man/tiny.Rd <<'EOF_FAKE_RD'
\name{tiny}
\title{Tiny changed}
EOF_FAKE_RD
  exit 0
fi

echo "unexpected Rscript invocation: $*" >&2
exit 1
EOF_FAKE_RSCRIPT
  chmod +x "${fake_bin}/Rscript"
  (
    cd "${idempotence_dir}"
    git init >/dev/null 2>&1
    if PATH="${fake_bin}:${PATH}" "${script}" --idempotence >/dev/null 2>&1; then
      echo "roxygen idempotence should detect untracked generated-file content changes" >&2
      exit 1
    fi
  )
}

run_document_validation_smoke() {
  local script="${repo_dir}/skills/r-docs-pkgdown/scripts/validate-document.R"
  local smoke_dir="${tmp_root}/document-validation"
  local dependency_sources="${smoke_dir}/dependency-sources"
  local dependency_library="${smoke_dir}/dependency-library"
  local package_dir="${smoke_dir}/tinyarticle"
  local stdout_file="${smoke_dir}/document-validation.stdout"

  require_command R
  require_command Rscript
  mkdir -p \
    "${dependency_sources}/rmarkdown/R" \
    "${dependency_sources}/pkgdown/R" \
    "${dependency_library}" \
    "${package_dir}/R" \
    "${package_dir}/inst/doc" \
    "${package_dir}/vignettes"

  cat >"${dependency_sources}/rmarkdown/DESCRIPTION" <<'EOF_RMARKDOWN_DESCRIPTION'
Package: rmarkdown
Type: Package
Title: Smoke-Test R Markdown Stub
Version: 0.0.0
Authors@R: person("Skill", "Smoke", email = "smoke@example.invalid", role = c("aut", "cre"))
Description: Minimal render implementation for repository smoke tests.
Imports: tinyarticle
License: MIT
Encoding: UTF-8
EOF_RMARKDOWN_DESCRIPTION
  printf '%s\n' 'export(render)' 'importFrom(tinyarticle, tiny_value)' >"${dependency_sources}/rmarkdown/NAMESPACE"
  cat >"${dependency_sources}/rmarkdown/R/render.R" <<'EOF_RMARKDOWN_R'
render <- function(input, output_dir, envir, quiet) {
  stopifnot(file.exists(input), is.environment(envir), isTRUE(quiet))
  stopifnot(identical(tiny_value(), 2L))
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  output <- file.path(output_dir, paste0(tools::file_path_sans_ext(basename(input)), ".html"))
  writeLines(as.character(tinyarticle::tiny_value()), output)
  normalizePath(output, mustWork = TRUE)
}
EOF_RMARKDOWN_R

  cat >"${dependency_sources}/pkgdown/DESCRIPTION" <<'EOF_PKGDOWN_DESCRIPTION'
Package: pkgdown
Type: Package
Title: Smoke-Test pkgdown Stub
Version: 0.0.0
Authors@R: person("Skill", "Smoke", email = "smoke@example.invalid", role = c("aut", "cre"))
Description: Minimal article implementation for repository smoke tests.
License: MIT
Encoding: UTF-8
EOF_PKGDOWN_DESCRIPTION
  printf '%s\n' 'export(as_pkgdown)' 'export(build_article)' >"${dependency_sources}/pkgdown/NAMESPACE"
  cat >"${dependency_sources}/pkgdown/R/build-article.R" <<'EOF_PKGDOWN_R'
as_pkgdown <- function(pkg, override) {
  stopifnot(dir.exists(pkg))
  list(
    dst_path = file.path(override$destination, "dev"),
    vignettes = data.frame(
      name = c("tiny", "articles/example"),
      file_out = c("articles/tiny.html", "articles/example.html")
    )
  )
}
build_article <- function(name, pkg, new_process, quiet) {
  stopifnot(
    name %in% pkg$vignettes$name,
    identical(new_process, FALSE),
    isTRUE(quiet),
    requireNamespace("tinyarticle", quietly = TRUE)
  )
  article_dir <- file.path(pkg$dst_path, "articles")
  dir.create(article_dir, recursive = TRUE, showWarnings = FALSE)
  output <- file.path(article_dir, Sys.getenv("STUB_OUTPUT", paste0(basename(name), ".html")))
  writeLines(as.character(tinyarticle::tiny_value()), output)
  invisible(output)
}
EOF_PKGDOWN_R

  cat >"${package_dir}/DESCRIPTION" <<'EOF_PACKAGE_DESCRIPTION'
Package: tinyarticle
Type: Package
Title: Tiny Article Package
Version: 0.0.0
Authors@R: person("Skill", "Smoke", email = "smoke@example.invalid", role = c("aut", "cre"))
Description: Minimal package for document-validation smoke tests.
License: MIT
Encoding: UTF-8
EOF_PACKAGE_DESCRIPTION
  printf '%s\n' 'export(tiny_value)' >"${package_dir}/NAMESPACE"
  printf '%s\n' 'tiny_value <- function() 1L' >"${package_dir}/R/tiny.R"
  printf '%s\n' 'installed proof' >"${package_dir}/inst/doc/proof.txt"
  printf '%s\n' '---' 'title: Tiny' '---' 'Smoke test.' >"${package_dir}/vignettes/tiny.Rmd"

  # The renderer imports a package that already has an older installation.
  R CMD INSTALL --library="${dependency_library}" "${package_dir}" >/dev/null 2>&1
  printf '%s\n' 'tiny_value <- function() 2L' >"${package_dir}/R/tiny.R"
  R_LIBS_USER="${dependency_library}" R CMD INSTALL --library="${dependency_library}" \
    "${dependency_sources}/rmarkdown" >/dev/null 2>&1
  R CMD INSTALL --library="${dependency_library}" \
    "${dependency_sources}/pkgdown" >/dev/null 2>&1

  Rscript --vanilla "${script}" --help >/dev/null
  assert_usage_error \
    "document-validation-missing-mode" \
    "choose exactly one of --rmarkdown or --pkgdown" \
    Rscript --vanilla "${script}"
  assert_usage_error \
    "document-validation-artifact-without-build" \
    "--expect-installed-doc requires --build-source" \
    Rscript --vanilla "${script}" \
      --rmarkdown vignettes/tiny.Rmd \
      --expect-installed-doc proof.txt

  (
    cd "${package_dir}"
    R_LIBS_USER="${dependency_library}" \
      Rscript --vanilla "${script}" \
        --rmarkdown vignettes/tiny.Rmd \
        --build-source \
        --expect-installed-doc proof.txt >"${stdout_file}"
  )
  grep -Fq \
    "Validated rmarkdown target vignettes/tiny.Rmd using a temporary install of the built source tarball." \
    "${stdout_file}"
  [[ ! -e "${package_dir}/tiny.html" ]] || fail_assertion

  (
    cd "${package_dir}"
    R_LIBS_USER="${dependency_library}" \
      Rscript --vanilla "${script}" --pkgdown tiny >"${stdout_file}"
  )
  grep -Fq \
    "Validated pkgdown target tiny using a temporary install of the source directory." \
    "${stdout_file}"
  [[ ! -d "${package_dir}/docs" ]] || fail_assertion

  (
    cd "${package_dir}"
    export R_LIBS_USER="${dependency_library}"
    Rscript --vanilla "${script}" --pkgdown articles/example >/dev/null
    for output in other.html unrelated.css; do
      if STUB_OUTPUT="${output}" Rscript --vanilla "${script}" --pkgdown articles/example \
        >"${stdout_file}" 2>"${smoke_dir}/missing.stderr"; then
        echo "document validation accepted ${output} instead of the requested article" >&2
        exit 1
      fi
      grep -Fq "pkgdown did not produce the requested article: articles/example" "${smoke_dir}/missing.stderr"
    done
  )

  (
    cd "${package_dir}"
    if R_LIBS_USER="${dependency_library}" VALIDATOR="${script}" Rscript --vanilla \
      -e 'loadNamespace("tinyarticle"); source(Sys.getenv("VALIDATOR"))' --pkgdown tiny \
      >"${stdout_file}" 2>"${smoke_dir}/stale.stderr"; then
      echo "document validation accepted an already loaded stale namespace" >&2
      exit 1
    fi
    grep -Fq "tinyarticle is loaded from outside the temporary library" "${smoke_dir}/stale.stderr"
  )
}

require_command Rscript
require_command python3
python3 "${repo_dir}/scripts/test-rmd-format.py"
python3 "${repo_dir}/skills/r-docs-pkgdown/scripts/render-rmd-review.py" --help >/dev/null
python3 "${repo_dir}/skills/r-docs-pkgdown/scripts/render-rmd-review.py" --self-test >/dev/null
python3 "${repo_dir}/scripts/test-article-html.py"
run_roxygen_smoke
run_document_validation_smoke
