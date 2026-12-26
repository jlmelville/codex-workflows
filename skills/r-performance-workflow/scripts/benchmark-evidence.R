#!/usr/bin/env Rscript

usage <- function() {
  cat(
    "Usage: benchmark-evidence.R cases.R [--reps N] [--seed N] [--baseline NAME] [--out PREFIX]\n",
    "\n",
    "cases.R must define benchmark_cases, a list of zero-argument functions with unique names.\n",
    "Optional objects: benchmark_setup() and benchmark_metadata, a named list of scalar values.\n",
    "Custom metadata field names must be unique across the report.\n",
    "--seed sets the starting seed for repetitions, before benchmark_setup() and the case run.\n",
    "Use set.seed() in cases.R for random inputs generated while that file loads.\n",
    sep = ""
  )
}

parse_integer <- function(value) {
  number <- suppressWarnings(as.numeric(value))
  if (!is.finite(number) || number != trunc(number) || abs(number) > .Machine$integer.max) {
    return(NA_integer_)
  }
  as.integer(number)
}

parse_args <- function(args) {
  if (length(args) < 1L || args[[1L]] %in% c("-h", "--help")) {
    usage()
    quit(status = if (length(args) < 1L) 1L else 0L)
  }

  opts <- list(
    cases = args[[1L]],
    reps = 5L,
    seed = 1L,
    baseline = NA_character_,
    out = "benchmark-evidence"
  )

  i <- 2L
  while (i <= length(args)) {
    key <- args[[i]]
    if (!key %in% c("--reps", "--seed", "--baseline", "--out")) {
      stop("Unknown argument: ", key, call. = FALSE)
    }
    if (i == length(args)) {
      stop("Missing value for ", key, call. = FALSE)
    }
    value <- args[[i + 1L]]
    if (key == "--reps") {
      opts$reps <- parse_integer(value)
    } else if (key == "--seed") {
      opts$seed <- parse_integer(value)
    } else if (key == "--baseline") {
      opts$baseline <- value
    } else if (key == "--out") {
      opts$out <- value
    }
    i <- i + 2L
  }

  if (is.na(opts$reps) || opts$reps < 1L) {
    stop("--reps must be a positive integer", call. = FALSE)
  }
  if (is.na(opts$seed)) {
    stop("--seed must be an integer", call. = FALSE)
  }
  if (length(opts$out) != 1L || is.na(opts$out) || !nzchar(opts$out)) {
    stop("--out must be a non-empty path prefix", call. = FALSE)
  }
  opts
}

canonical_future_path <- function(path) {
  candidate <- path
  suffix <- character()
  while (!file.exists(candidate)) {
    parent <- dirname(candidate)
    if (identical(parent, candidate)) {
      stop("cannot resolve output path through an existing parent: ", path, call. = FALSE)
    }
    suffix <- c(basename(candidate), suffix)
    candidate <- parent
  }
  if (length(suffix) > 0L && !dir.exists(candidate)) {
    stop("output parent is not a directory: ", candidate, call. = FALSE)
  }

  canonical <- normalizePath(candidate, winslash = "/", mustWork = TRUE)
  if (length(suffix) > 0L) {
    canonical <- do.call(file.path, c(list(canonical), as.list(suffix)))
  }
  canonical
}

filesystem_identity <- function(path) {
  stat <- Sys.which("stat")
  system_name <- unname(Sys.info()[["sysname"]])
  if (!nzchar(stat) || !system_name %in% c("Linux", "Darwin")) {
    return(NA_character_)
  }

  canonical <- normalizePath(path, winslash = "/", mustWork = TRUE)
  args <- if (identical(system_name, "Darwin")) {
    c("-f", "%d:%i", shQuote(canonical))
  } else {
    c("-Lc", "%d:%i", shQuote(canonical))
  }
  result <- suppressWarnings(system2(stat, args, stdout = TRUE, stderr = TRUE))
  if (!is.null(attr(result, "status")) || length(result) != 1L) {
    return(NA_character_)
  }
  trimws(result[[1L]])
}

preflight_outputs <- function(paths) {
  for (path in paths) {
    link_target <- Sys.readlink(path)
    if (!is.na(link_target) && nzchar(link_target)) {
      stop("output must not be a symlink: ", path, call. = FALSE)
    }
    if (dir.exists(path)) {
      stop("output path is a directory: ", path, call. = FALSE)
    }
  }

  canonical <- vapply(paths, canonical_future_path, character(1L))
  if (anyDuplicated(canonical)) {
    stop("output paths alias the same destination", call. = FALSE)
  }

  existing <- file.exists(paths)
  if (sum(existing) > 1L) {
    identities <- vapply(paths[existing], filesystem_identity, character(1L))
    if (anyNA(identities)) {
      stop("cannot verify existing output identities on this platform", call. = FALSE)
    }
    if (anyDuplicated(identities)) {
      stop("existing outputs alias the same filesystem object", call. = FALSE)
    }
  }

  invisible(canonical)
}

source_cases <- function(path) {
  env <- new.env(parent = globalenv())
  sys.source(path, envir = env)

  if (!exists("benchmark_cases", envir = env, inherits = FALSE)) {
    stop("cases file must define benchmark_cases", call. = FALSE)
  }
  cases <- get("benchmark_cases", envir = env, inherits = FALSE)
  if (!is.list(cases) || length(cases) == 0L || is.null(names(cases)) ||
      anyNA(names(cases)) || any(names(cases) == "")) {
    stop("benchmark_cases must be a non-empty named list", call. = FALSE)
  }
  duplicate <- anyDuplicated(names(cases))
  if (duplicate > 0L) {
    stop("duplicate case name: ", names(cases)[[duplicate]], call. = FALSE)
  }
  if (!all(vapply(cases, is.function, logical(1)))) {
    stop("every benchmark_cases entry must be a function", call. = FALSE)
  }

  setup <- NULL
  if (exists("benchmark_setup", envir = env, inherits = FALSE)) {
    setup <- get("benchmark_setup", envir = env, inherits = FALSE)
    if (!is.function(setup)) {
      stop("benchmark_setup must be a function when defined", call. = FALSE)
    }
  }

  metadata <- list()
  if (exists("benchmark_metadata", envir = env, inherits = FALSE)) {
    metadata <- get("benchmark_metadata", envir = env, inherits = FALSE)
    if (!is.list(metadata) || is.null(names(metadata))) {
      stop("benchmark_metadata must be a named list when defined", call. = FALSE)
    }
  }

  list(cases = cases, setup = setup, metadata = metadata)
}

time_case <- function(name, fun, reps, seed, setup) {
  rows <- vector("list", reps)
  for (rep in seq_len(reps)) {
    set.seed(seed + rep - 1L)
    if (!is.null(setup)) {
      setup()
    }
    timing <- system.time(value <- fun())
    rows[[rep]] <- data.frame(
      case = name,
      rep = rep,
      elapsed = unname(timing[["elapsed"]]),
      user = unname(timing[["user.self"]]),
      system = unname(timing[["sys.self"]]),
      result_class = paste(class(value), collapse = "/"),
      result_length = length(value),
      stringsAsFactors = FALSE
    )
  }
  do.call(rbind, rows)
}

summarize_results <- function(results, baseline) {
  cases <- split(results, results$case)
  case_order <- unique(results$case)
  summary <- do.call(
    rbind,
    lapply(case_order, function(name) {
      elapsed <- cases[[name]]$elapsed
      data.frame(
        case = name,
        reps = length(elapsed),
        median_elapsed = median(elapsed),
        min_elapsed = min(elapsed),
        max_elapsed = max(elapsed),
        stringsAsFactors = FALSE
      )
    })
  )

  baseline_elapsed <- summary$median_elapsed[summary$case == baseline]
  if (length(baseline_elapsed) == 1L && is.finite(baseline_elapsed) &&
      baseline_elapsed > 0) {
    summary$relative_speed <- baseline_elapsed / summary$median_elapsed
    summary$relative_speed[summary$median_elapsed <= 0] <- NA_real_
  } else {
    stop("Benchmark baseline has non-positive or non-finite median elapsed time: ",
      baseline,
      call. = FALSE
    )
  }
  summary
}

replay_command <- function() {
  args <- commandArgs()[-1L]
  file_index <- grep("^--file=", args)[[1L]]
  script <- sub("^--file=", "", args[[file_index]])
  # R encodes spaces as ~+~ in the --file argument.
  script <- gsub("~+~", " ", script, fixed = TRUE)
  flags <- head(args, file_index - 1L)
  # Rscript adds these two flags before the caller's startup options.
  if (identical(head(flags, 2L), c("--no-echo", "--no-restore"))) {
    flags <- tail(flags, -2L)
  }
  arguments <- c(flags, script, commandArgs(trailingOnly = TRUE))
  paste(c("Rscript", shQuote(arguments, type = "sh")), collapse = " ")
}

write_markdown <- function(path, metadata, summary) {
  con <- file(path, open = "w", encoding = "UTF-8")
  on.exit(close(con), add = TRUE)

  cat("# Benchmark Evidence\n\n", file = con)
  cat("## Command\n\n", file = con)
  cat("```sh\n", file = con)
  cat(replay_command(), "\n", sep = "", file = con)
  cat("```\n\n", file = con)

  cat("## Metadata\n\n", file = con)
  for (name in names(metadata)) {
    cat("- ", name, ": ", as.character(metadata[[name]]), "\n", sep = "", file = con)
  }

  cat("\n## Summary\n\n", file = con)
  cat("| case | reps | median_elapsed | min_elapsed | max_elapsed | relative_speed |\n", file = con)
  cat("|---|---:|---:|---:|---:|---:|\n", file = con)
  for (i in seq_len(nrow(summary))) {
    cat(
      "| ", summary$case[[i]],
      " | ", summary$reps[[i]],
      " | ", sprintf("%.6f", summary$median_elapsed[[i]]),
      " | ", sprintf("%.6f", summary$min_elapsed[[i]]),
      " | ", sprintf("%.6f", summary$max_elapsed[[i]]),
      " | ", sprintf("%.3f", summary$relative_speed[[i]]),
      " |\n",
      sep = "",
      file = con
    )
  }
}

publish_files <- function(staged, destinations) {
  backups <- rep(NA_character_, length(destinations))
  published <- rep(FALSE, length(destinations))
  complete <- FALSE

  on.exit({
    if (!complete) {
      for (i in which(published)) {
        unlink(destinations[[i]], force = TRUE)
      }
      for (i in which(!is.na(backups))) {
        if (file.exists(backups[[i]]) &&
            !file.rename(backups[[i]], destinations[[i]])) {
          warning("failed to restore output after publication error: ", destinations[[i]])
        }
      }
    }
  }, add = TRUE)

  for (i in seq_along(destinations)) {
    if (!file.exists(destinations[[i]])) {
      next
    }
    backups[[i]] <- tempfile(
      ".benchmark-backup-",
      tmpdir = dirname(destinations[[i]])
    )
    if (!file.rename(destinations[[i]], backups[[i]])) {
      stop("failed to preserve existing output: ", destinations[[i]], call. = FALSE)
    }
  }

  for (i in seq_along(destinations)) {
    if (!file.rename(staged[[i]], destinations[[i]])) {
      stop("failed to publish output: ", destinations[[i]], call. = FALSE)
    }
    published[[i]] <- TRUE
  }

  complete <- TRUE
  unlink(backups[!is.na(backups)], force = TRUE)
}

write_output_bundle <- function(paths, metadata, results, summary) {
  output_dir <- dirname(paths[[1L]])
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  if (!dir.exists(output_dir)) {
    stop("failed to create output directory: ", output_dir, call. = FALSE)
  }

  staged <- c(
    tempfile(".benchmark-stage-", tmpdir = output_dir, fileext = ".csv"),
    tempfile(".benchmark-stage-", tmpdir = output_dir, fileext = ".md")
  )
  on.exit(unlink(staged, force = TRUE), add = TRUE)

  write.csv(results, staged[[1L]], row.names = FALSE)
  write_markdown(staged[[2L]], metadata, summary)
  publish_files(staged, paths)
}

main <- function() {
  opts <- parse_args(commandArgs(trailingOnly = TRUE))
  output_paths <- c(
    csv = paste0(opts$out, ".csv"),
    markdown = paste0(opts$out, ".md")
  )
  output_paths <- preflight_outputs(output_paths)
  loaded <- source_cases(opts$cases)
  case_names <- names(loaded$cases)
  if (is.na(opts$baseline)) {
    opts$baseline <- case_names[[1L]]
  } else if (!opts$baseline %in% case_names) {
    stop("Unknown benchmark baseline: ", opts$baseline, call. = FALSE)
  }

  metadata <- c(
    opts[c("cases", "reps", "seed", "baseline")],
    list(
      r_version = paste(R.version$major, R.version$minor, sep = "."),
      platform = R.version$platform
    ),
    loaded$metadata
  )
  duplicate <- anyDuplicated(names(metadata))
  if (duplicate > 0L) {
    stop("Rename duplicate benchmark_metadata field '", names(metadata)[[duplicate]], "'",
      call. = FALSE
    )
  }
  for (field in names(loaded$metadata)) {
    value <- loaded$metadata[[field]]
    if (!is.atomic(value) || length(value) != 1L || !is.null(dim(value))) {
      stop("benchmark_metadata field '", field, "' must be a scalar", call. = FALSE)
    }
  }

  results <- do.call(
    rbind,
    lapply(case_names, function(name) {
      time_case(name, loaded$cases[[name]], opts$reps, opts$seed, loaded$setup)
    })
  )
  summary <- summarize_results(results, opts$baseline)

  write_output_bundle(output_paths, metadata, results, summary)

  print(summary, row.names = FALSE)
  cat("Wrote ", output_paths[["csv"]], "\n", sep = "")
  cat("Wrote ", output_paths[["markdown"]], "\n", sep = "")
}

main()
