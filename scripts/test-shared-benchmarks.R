# Run against the existing manifest smoke fixture. Nothing needs cloud access.
args <- commandArgs(TRUE)
# Mimic profile startup, when only base R is attached.
source(args[1L])
library(utils)
root <- args[2L]
settings <- args[3L]
stage <- file.path(root, "selected bundles")
fails <- function(expr, message) {
  error <- tryCatch({ force(expr); NULL }, error = conditionMessage)
  stopifnot(!is.null(error), grepl(message, error, fixed = TRUE))
}

catalog <- benchmarks$prepare(stage, full = "tiny", graph = "tiny")
stopifnot(
  identical(catalog$components, c("full", "graph")),
  !any(c("path", "notes") %in% names(catalog)),
  identical(catalog$source_sha256, rep(catalog$sha256[1L], 2L)),
  identical(sort(list.files(stage)), c("catalog.tsv", "tiny.graph.rds", "tinyl.Rda"))
)
# With an explicit folder, modern R can load the bundle without external tools.
if (getRversion() >= "4.5.0") {
  original_path <- Sys.getenv("PATH")
  Sys.setenv(PATH = root)
  stopifnot(identical(benchmarks$load("tiny", root = stage)$X, matrix(1:4, nrow = 2)))
  Sys.setenv(PATH = original_path)
}
fails(benchmarks$prepare(stage, full = "tiny"), "new directory")
bad <- file.path(root, "bad")
fails(benchmarks$prepare(bad, graph = "array_graph", manifest = file.path(root, "invalid.tsv")),
      "nn$idx")
stopifnot(!file.exists(file.path(bad, "catalog.tsv")))

# The consumer has no local manifest. Record every request to the test remote.
writeLines('{"r_datasets":{"remote":"test:selected bundles"}}', settings)
log <- file.path(root, "requests")
client <- file.path(root, "rclone")
writeLines(c(
  "#!/bin/sh", "set -eu",
  '[ "$1" = copyto ] && [ "$2" = -- ] || exit 1',
  'echo "$3" >> "$REQUEST_LOG"',
  'cp "$DATA_ROOT/${3#test:}" "$4"'
), client)
Sys.chmod(client, "0700")
cache <- file.path(root, "cache")
Sys.setenv(PATH = paste(root, Sys.getenv("PATH"), sep = .Platform$path.sep),
           R_USER_CACHE_DIR = cache, DATA_ROOT = root, REQUEST_LOG = log)
stopifnot(nrow(benchmarks$catalog()) == 2L, identical(benchmarks$load(), benchmarks$catalog()))
fails(benchmarks$load("absent"), "No matching bundle")
graph <- benchmarks$load("tiny", "graph")
stopifnot(
  identical(names(graph), c("Y", "nn")),
  identical(benchmarks$load("tiny", "graph"), graph),
  identical(basename(readLines(log)), c("catalog.tsv", "tiny.graph.rds"))
)

# A failed transfer must leave the verified graph available offline.
full <- file.path(stage, "tinyl.Rda")
writeLines("damaged", full)
fails(benchmarks$load("tiny"), "SHA-256 mismatch")
stopifnot(identical(benchmarks$load("tiny", "graph"), graph), length(readLines(log)) == 3L)
stopifnot(file.copy(file.path(root, "tinyl.Rda"), full, overwrite = TRUE))
bundle <- benchmarks$load("tiny")
stopifnot(identical(bundle$X, matrix(1:4, nrow = 2)), identical(bundle[c("Y", "nn")], graph),
          !exists("tiny", envir = .GlobalEnv, inherits = FALSE),
          length(list.files(cache, recursive = TRUE)) == 2L)

# A bad refresh must not replace a usable catalog.
writeLines("invalid", file.path(stage, "catalog.tsv"))
fails(benchmarks$load(refresh = TRUE), "Invalid benchmark catalog")
stopifnot(identical(tail(basename(readLines(log)), 1L), "catalog.tsv"))
stopifnot(nrow(benchmarks$catalog()) == 2L, identical(benchmarks$load("tiny"), bundle))
