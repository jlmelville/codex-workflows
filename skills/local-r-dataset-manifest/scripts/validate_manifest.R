#!/usr/bin/env Rscript

dataset_setting <- function(field) {
  config <- Sys.getenv("XDG_CONFIG_HOME")
  if (!nzchar(config)) config <- path.expand("~/.config")
  if (!startsWith(config, "/")) {
    stop("Use an absolute XDG_CONFIG_HOME.", call. = FALSE)
  }
  settings <- file.path(config, "codex-workflows", "resources.json")
  hint <- if (field == "manifest") {
    paste0("Set r_datasets.manifest to an absolute path in ", settings, " or pass --manifest PATH.")
  } else {
    paste0("Set r_datasets.remote to a local absolute path or rclone remote:path in ", settings)
  }
  if (!file.exists(settings)) stop(hint, call. = FALSE)
  if (!nzchar(Sys.which("python3"))) {
    stop("Reading resources.json requires Python 3.", call. = FALSE)
  }

  # Use the standard JSON parser without requiring packages in the user's R library.
  reader <- 'import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    path = json.load(f)["r_datasets"][sys.argv[2]]
if not isinstance(path, str) or not path.isprintable():
    sys.exit(1)
print(path)'
  path <- suppressWarnings(system2(
    "python3", c("-I", "-c", shQuote(reader), shQuote(settings), shQuote(field)),
    stdout = TRUE, stderr = FALSE
  ))
  if (!is.null(attr(path, "status")) || length(path) != 1L ||
      !(startsWith(path, "/") ||
        (field == "remote" && grepl("^[[:alnum:]_][[:alnum:]_.-]*:.+", path)))) {
    stop("Invalid or unreadable configuration. ", hint, call. = FALSE)
  }
  path
}

neighbor_count <- 150L
bundle_basename <- function(name) paste0(name, "l.Rda")

required_columns <- c(
  "file", "path", "basename", "X_nrow", "X_ncol", "Y_nrow", "Y_ncol",
  "Y_length", "Y_class", "Y_colnames", "color_by", "nn_idx_dim",
  "nn_dist_dim", "nn_k", "notes"
)

usage <- function(status = 0L) {
  cat(
    "Usage: Rscript --vanilla validate_manifest.R [--manifest PATH] [--draft PATH] [--replace] [--max-rows N]\n",
    "\n",
    "Defaults:\n",
    "  --manifest r_datasets.manifest in codex-workflows/resources.json under XDG_CONFIG_HOME\n",
    "             (defaults to ~/.config, requires Python 3). An explicit path skips configuration.\n",
    "  --draft    file.path(tempdir(), 'R-datasets-manifest.tsv')\n",
    "             Choose a path distinct from the manifest and every listed dataset.\n",
    "  --replace  requires a nonempty manifest and a full run without --draft /dev/null\n",
    sep = ""
  )
  quit(status = status)
}

parse_args <- function(args) {
  opts <- list(
    manifest = NULL,
    draft = file.path(tempdir(), "R-datasets-manifest.tsv"),
    replace = FALSE,
    max_rows = NA_integer_
  )

  i <- 1L
  while (i <= length(args)) {
    arg <- args[[i]]
    if (arg == "--help" || arg == "-h") {
      usage(0L)
    } else if (arg == "--replace") {
      opts$replace <- TRUE
      i <- i + 1L
    } else if (arg %in% c("--manifest", "--draft", "--max-rows")) {
      if (i == length(args)) {
        stop(arg, " requires a value", call. = FALSE)
      }
      value <- args[[i + 1L]]
      if (arg == "--manifest") {
        opts$manifest <- value
      } else if (arg == "--draft") {
        opts$draft <- value
      } else {
        opts$max_rows <- as.integer(value)
        if (is.na(opts$max_rows) || opts$max_rows < 1L) {
          stop("--max-rows must be a positive integer", call. = FALSE)
        }
      }
      i <- i + 2L
    } else {
      stop("Unknown argument: ", arg, call. = FALSE)
    }
  }

  if (opts$replace && !is.na(opts$max_rows)) {
    stop("--replace cannot be combined with --max-rows", call. = FALSE)
  }
  if (opts$replace && identical(canonical_path(opts$draft), "/dev/null")) {
    stop("--replace cannot be combined with --draft /dev/null", call. = FALSE)
  }
  if (is.null(opts$manifest)) opts$manifest <- dataset_setting("manifest")

  opts
}

canonical_path <- function(path, must_work = FALSE) {
  normalizePath(path, winslash = "/", mustWork = must_work)
}

path_is_within <- function(path, root) {
  normalized_path <- canonical_path(path, must_work = FALSE)
  normalized_root <- canonical_path(root, must_work = TRUE)
  identical(normalized_path, normalized_root) ||
    startsWith(normalized_path, paste0(normalized_root, "/"))
}

write_manifest <- function(rows, path) {
  write.table(
    rows, file = path, sep = "\t", quote = TRUE, qmethod = "double",
    row.names = FALSE, na = ""
  )
}

replace_file_atomically <- function(rows, destination) {
  destination <- canonical_path(destination, must_work = TRUE)
  staged <- tempfile(".manifest-stage-", tmpdir = dirname(destination))
  on.exit(unlink(staged, force = TRUE), add = TRUE)

  # The review draft is an output. Only validated rows can replace the manifest.
  tryCatch(
    write_manifest(rows, staged),
    error = function(e) {
      stop("failed to stage replacement beside manifest: ", conditionMessage(e), call. = FALSE)
    }
  )
  if (!identical(as.list(read_manifest(staged)), lapply(rows, as.character))) {
    stop("staged manifest differs from validated rows", call. = FALSE)
  }
  mode <- file.info(destination)$mode
  if (!is.na(mode)) {
    Sys.chmod(staged, mode = mode)
  }
  if (!file.rename(staged, destination)) {
    stop("failed to atomically replace manifest: ", destination, call. = FALSE)
  }
}

empty_string <- function(x) {
  if (length(x) == 0L || is.null(x)) {
    ""
  } else if (all(is.na(x))) {
    ""
  } else {
    paste(x, collapse = ",")
  }
}

dim_string <- function(x) {
  d <- dim(x)
  if (is.null(d) || length(d) < 2L) {
    ""
  } else {
    paste(d, collapse = "x")
  }
}

scalar <- function(x) {
  if (length(x) == 0L || is.null(x) || is.na(x)) {
    ""
  } else {
    as.character(x)
  }
}

field <- function(row, name) {
  if (!name %in% names(row)) {
    ""
  } else {
    scalar(row[[name]])
  }
}

read_manifest <- function(path) {
  if (!file.exists(path)) {
    stop("manifest not found: ", path, call. = FALSE)
  }
  manifest <- read.delim(
    path,
    check.names = FALSE,
    colClasses = "character",
    na.strings = character()
  )
  duplicate <- anyDuplicated(names(manifest))
  if (duplicate > 0L) {
    stop("duplicate manifest column: ", names(manifest)[duplicate], call. = FALSE)
  }
  missing <- setdiff(required_columns, names(manifest))
  if (length(missing) > 0L) {
    stop("manifest missing columns: ", paste(missing, collapse = ", "), call. = FALSE)
  }
  if (nrow(manifest) == 0L) {
    stop("manifest has no data rows", call. = FALSE)
  }
  duplicate <- anyDuplicated(manifest$file)
  if (duplicate > 0L) {
    stop("duplicate manifest dataset: ", manifest$file[duplicate], call. = FALSE)
  }
  manifest
}

load_bundle <- function(path, expected_name) {
  env <- new.env(parent = emptyenv())
  object_names <- load(path, envir = env)
  if (length(object_names) != 1L) {
    stop("expected one object, found: ", paste(object_names, collapse = ", "), call. = FALSE)
  }
  if (!identical(object_names, expected_name)) {
    stop("expected object '", expected_name, "', found '", object_names, "'", call. = FALSE)
  }
  bundle <- env[[expected_name]]
  if (is.null(bundle)) stop(expected_name, " is NULL", call. = FALSE)
  bundle
}

inspect_row <- function(row, data_root, keep_bundle = FALSE) {
  errors <- character()
  name <- field(row, "file")
  path <- field(row, "path")
  manifest_basename <- field(row, "basename")
  expected_basename <- bundle_basename(name)

  if (!identical(manifest_basename, expected_basename)) {
    errors <- c(errors, paste0("basename ", manifest_basename, " != ", expected_basename))
  }
  if (!identical(basename(path), expected_basename)) {
    errors <- c(errors, paste0("path basename ", basename(path), " != ", expected_basename))
  }
  if (!path_is_within(path, data_root)) {
    errors <- c(errors, paste0("path is outside data root: ", path))
    return(list(errors = errors, row = NULL, nn_rows_match = NA, nn_k = NA_integer_))
  }
  if (!file.exists(path)) {
    errors <- c(errors, paste0("expected file is missing: ", path))
    return(list(errors = errors, row = NULL, nn_rows_match = NA, nn_k = NA_integer_))
  }

  obj <- tryCatch(
    load_bundle(path, name),
    error = function(e) {
      errors <<- c(errors, conditionMessage(e))
      NULL
    }
  )
  if (is.null(obj)) {
    return(list(errors = errors, row = NULL, nn_rows_match = NA, nn_k = NA_integer_))
  }

  if (!is.list(obj)) {
    errors <- c(errors, paste0("object is not a list: ", paste(class(obj), collapse = "/")))
  }
  for (required_name in c("X", "Y", "nn")) {
    if (!required_name %in% names(obj)) {
      errors <- c(errors, paste0("missing list element: ", required_name))
    }
  }
  if (length(errors) > 0L) {
    return(list(errors = errors, row = NULL, nn_rows_match = NA, nn_k = NA_integer_))
  }

  x <- obj$X
  y <- obj$Y
  nn <- obj$nn

  if (!is.matrix(x)) {
    errors <- c(errors, paste0("X is not a matrix: ", paste(class(x), collapse = "/")))
  }
  if (!is.list(nn)) {
    errors <- c(errors, paste0("nn is not a list: ", paste(class(nn), collapse = "/")))
  }
  for (required_name in c("idx", "dist")) {
    if (!required_name %in% names(nn)) {
      errors <- c(errors, paste0("missing nn element: ", required_name))
    }
  }
  if (length(errors) > 0L) {
    return(list(errors = errors, row = NULL, nn_rows_match = NA, nn_k = NA_integer_))
  }

  x_dim <- dim(x)
  y_dim <- dim(y)
  idx_dim <- dim(nn$idx)
  dist_dim <- dim(nn$dist)
  nn_k <- if (length(idx_dim) == 2L) idx_dim[[2L]] else NA_integer_
  nn_rows_match <- length(idx_dim) == 2L && length(dist_dim) == 2L &&
    idx_dim[[1L]] == x_dim[[1L]] &&
    dist_dim[[1L]] == x_dim[[1L]]

  if (is.na(nn_k) || nn_k != neighbor_count) {
    errors <- c(errors, paste0("nn$idx is not nrow(X) x ", neighbor_count, ": ", dim_string(nn$idx)))
  }
  if (length(dist_dim) != 2L || dist_dim[[2L]] != neighbor_count) {
    errors <- c(errors, paste0("nn$dist is not nrow(X) x ", neighbor_count, ": ", dim_string(nn$dist)))
  }
  if (!isTRUE(nn_rows_match)) {
    errors <- c(errors, "nn row counts do not match nrow(X)")
  }

  row_out <- data.frame(
    file = name,
    path = path,
    basename = expected_basename,
    X_nrow = x_dim[[1L]],
    X_ncol = x_dim[[2L]],
    Y_nrow = if (is.null(y_dim)) length(y) else y_dim[[1L]],
    Y_ncol = if (is.null(y_dim) || length(y_dim) < 2L) "" else y_dim[[2L]],
    Y_length = length(y),
    Y_class = paste(class(y), collapse = "/"),
    Y_colnames = empty_string(colnames(y)),
    color_by = field(row, "color_by"),
    nn_idx_dim = dim_string(nn$idx),
    nn_dist_dim = dim_string(nn$dist),
    nn_k = nn_k,
    notes = field(row, "notes"),
    check.names = FALSE,
    stringsAsFactors = FALSE
  )

  if (!identical(as.integer(row_out$X_nrow), as.integer(row$X_nrow))) {
    errors <- c(errors, paste0("manifest X_nrow mismatch: ", row$X_nrow, " != ", row_out$X_nrow))
  }
  if (!identical(as.integer(row_out$X_ncol), as.integer(row$X_ncol))) {
    errors <- c(errors, paste0("manifest X_ncol mismatch: ", row$X_ncol, " != ", row_out$X_ncol))
  }
  list(errors = errors, row = row_out, nn_rows_match = nn_rows_match, nn_k = nn_k,
       bundle = if (keep_bundle) obj)
}

main <- function() {
  opts <- parse_args(commandArgs(trailingOnly = TRUE))
  draft_path <- canonical_path(opts$draft)
  if (identical(canonical_path(opts$manifest, must_work = TRUE), draft_path)) {
    stop("--draft must not name the live manifest", call. = FALSE)
  }
  manifest <- read_manifest(opts$manifest)
  if (draft_path %in% canonical_path(manifest$path)) {
    stop("--draft must not name a dataset listed in the manifest", call. = FALSE)
  }
  if (!is.na(opts$max_rows)) {
    manifest <- manifest[seq_len(min(opts$max_rows, nrow(manifest))), , drop = FALSE]
  }
  data_root <- dirname(opts$manifest)

  results <- vector("list", nrow(manifest))
  all_errors <- character()

  for (i in seq_len(nrow(manifest))) {
    row <- manifest[i, , drop = FALSE]
    result <- inspect_row(row, data_root)
    results[[i]] <- result
    if (length(result$errors) > 0L) {
      all_errors <- c(all_errors, paste0(row$file, " -> ", row$path, "\n  ", result$errors))
    }
    rm(row, result)
    invisible(gc())
  }

  nn_k <- vapply(results, function(x) x$nn_k, integer(1L))
  nn_rows_match <- vapply(results, function(x) isTRUE(x$nn_rows_match), logical(1L))
  cat("rows ", nrow(manifest), "\n", sep = "")
  cat("errors ", length(all_errors), "\n", sep = "")
  cat("all_nn_k_", neighbor_count, " ", all(!is.na(nn_k) & nn_k == neighbor_count), "\n", sep = "")
  cat("all_nn_rows_match ", all(nn_rows_match), "\n", sep = "")

  if (length(all_errors) > 0L) {
    cat("\nValidation failures:\n", paste(all_errors, collapse = "\n"), "\n", sep = "")
    quit(status = 1L)
  }

  rows <- lapply(results, `[[`, "row")
  validated <- do.call(rbind, rows)
  if (!identical(validated$file, manifest$file)) {
    stop("draft must preserve every manifest row in order", call. = FALSE)
  }
  # Refresh known fields in place so local metadata keeps its values and column order.
  draft <- manifest
  draft[names(validated)] <- validated
  write_manifest(draft, opts$draft)
  cat("draft ", opts$draft, "\n", sep = "")

  if (opts$replace) {
    replace_file_atomically(draft, opts$manifest)
    cat("replaced ", opts$manifest, "\n", sep = "")
  }
}

if (sys.nframe() == 0L) tryCatch(
  main(),
  error = function(e) {
    cat("error: ", conditionMessage(e), "\n", sep = "", file = stderr())
    quit(status = 1L)
  }
)
