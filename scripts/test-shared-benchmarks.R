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

catalog <- benchmarks$prepare(stage, full = "tiny")
stopifnot(
  identical(catalog$components, c("X", "graph")),
  !any(c("path", "notes") %in% names(catalog)),
  length(unique(catalog$source_sha256)) == 1L,
  identical(sort(list.files(stage)), c("catalog.tsv", "tiny.graph.rds", "tiny.x.rds"))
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
partial <- file.path(root, "graph only")
invisible(benchmarks$prepare(partial, graph = "tiny"))
stopifnot(identical(names(readRDS(file.path(partial, "tiny.graph.rds"))), c("Y", "nn")))
fails(benchmarks$load("tiny", root = partial), "No matching bundle")
empty <- file.path(root, "empty")
dir.create(empty)
fails(benchmarks$publish(root = empty, manifest = file.path(root, "duplicate-dataset.tsv")),
      "duplicate manifest dataset: tiny")
stopifnot(identical(benchmarks$publish(root = empty), "tiny"))
benchmarks$publish("tiny", root = empty)
original <- benchmarks$load("tiny", root = stage)
stopifnot(identical(benchmarks$load("tiny", root = empty), original))

# A catalog entry alone cannot establish that both files are still present.
for (part in c("tiny.x.rds", "tiny.graph.rds")) {
  unlink(file.path(empty, part))
  stopifnot(identical(benchmarks$publish(root = empty), "tiny"))
  benchmarks$publish("tiny", root = empty)
  stopifnot(!length(benchmarks$publish(root = empty)),
            identical(benchmarks$load("tiny", root = empty), original))
}

# Repairing a missing part must not overwrite a conflicting sibling.
unlink(file.path(empty, "tiny.x.rds"))
conflict <- file.path(empty, "tiny.graph.rds")
writeLines("keep", conflict)
fails(benchmarks$publish("tiny", root = empty), "Conflicting file")
stopifnot(identical(readLines(conflict), "keep"), !file.exists(file.path(empty, "tiny.x.rds")))

stopifnot(identical(benchmarks$publish(root = partial), "tiny"))
fails(benchmarks$publish("tiny", root = partial), "replace = TRUE")
stopifnot(!file.exists(file.path(partial, "tiny.x.rds")),
          identical(benchmarks$load("tiny", "graph", root = partial), original[c("Y", "nn")]))
# A missing graph does not authorize publishing the rest of the bundle.
graph_catalog <- benchmarks$catalog(root = partial)
unlink(file.path(partial, "tiny.graph.rds"))
fails(benchmarks$publish("tiny", root = partial), "replace = TRUE")
stopifnot(identical(list.files(partial), "catalog.tsv"),
          identical(benchmarks$catalog(root = partial), graph_catalog))
benchmarks$publish("tiny", root = partial, replace = TRUE)
stopifnot(identical(benchmarks$load("tiny", root = partial), original))

# A publisher adds only named datasets and must opt in to source corrections.
other <- list(Y = 3:4, X = original$X * 2, note = "example", nn = original$nn)
save(other, file = file.path(root, "otherl.Rda"))
first <- read.delim(file.path(root, "manifest.tsv"))
second <- first
second$file <- "other"
second$basename <- "otherl.Rda"
second$path <- file.path(root, second$basename)
manifest <- file.path(root, "both.tsv")
write.table(rbind(first, second), manifest, sep = "\t", row.names = FALSE)
mixed <- file.path(root, "mixed")
fails(benchmarks$prepare(mixed, full = c("tiny", "other"), graph = "other", manifest = manifest),
      "both full and graph: other")
stopifnot(!file.exists(mixed))
benchmarks$prepare(mixed, full = "tiny", graph = "other", manifest = manifest)
stopifnot(identical(benchmarks$load("tiny", root = mixed), original),
          !file.exists(file.path(mixed, "other.x.rds")),
          identical(readRDS(file.path(mixed, "other.graph.rds")), other[c("Y", "nn")]))

publish <- function(...) benchmarks$publish(..., root = stage, manifest = manifest)
stopifnot(identical(publish(), "other"))
publish(c("other", "tiny"))
stopifnot(!length(publish()), identical(benchmarks$load("other", root = stage), other),
          identical(benchmarks$load("tiny", root = stage), original))
before <- file.info(file.path(stage, "catalog.tsv"))$mtime
publish("other")
stopifnot(identical(file.info(file.path(stage, "catalog.tsv"))$mtime, before))
other$X <- other$X + 10
save(other, file = second$path)
fails(publish("other"), "replace = TRUE")
publish("other", replace = TRUE)
stopifnot(identical(benchmarks$load("other", root = stage), other))
fails(benchmarks$publish("tiny", root = "test:no"), "local sync folder")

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
requests <- function() basename(readLines(log))
cached <- function() list.files(cache, recursive = TRUE)
stopifnot(nrow(benchmarks$catalog()) == 4L, identical(benchmarks$load(), benchmarks$catalog()))
fails(benchmarks$load("absent"), "No matching bundle")
graph <- benchmarks$load("tiny", "graph")
stopifnot(
  identical(graph, original[c("Y", "nn")]),
  identical(benchmarks$load("tiny", "graph"), graph),
  identical(requests(), c("catalog.tsv", "tiny.graph.rds"))
)

# A failed second transfer must leave the previous dataset available offline.
prior <- cached()
x <- file.path(stage, "other.x.rds")
saveRDS(other$X + 1, x)
fails(benchmarks$load("other"), "SHA-256 mismatch")
stopifnot(identical(cached(), prior), identical(benchmarks$load("tiny", "graph"), graph),
          identical(tail(requests(), 2), c("other.graph.rds", "other.x.rds")))
saveRDS(other$X, x)
stopifnot(identical(benchmarks$load("tiny"), original), length(cached()) == 3L,
          !exists("tiny", envir = .GlobalEnv, inherits = FALSE))
stopifnot(identical(benchmarks$load("other", "X"), other$X), length(cached()) == 2L,
          identical(tail(requests(), 2), c("tiny.x.rds", "other.x.rds")))
stopifnot(identical(benchmarks$load("other"), other), length(cached()) == 3L,
          identical(tail(requests(), 2), c("other.x.rds", "other.graph.rds")))

# A valid new catalog can arrive before the replacement data finishes syncing.
prior <- cached()
prior_catalog <- benchmarks$catalog()
previous <- other
other$note <- "revised"
other$X <- other$X + 1
save(other, file = second$path)
publish("other", replace = TRUE)
saveRDS(previous$X, x)
fails(benchmarks$load("other", refresh = TRUE), "SHA-256 mismatch")
after_failure <- requests()
stopifnot(identical(cached(), prior), identical(benchmarks$catalog(), prior_catalog),
          identical(benchmarks$load("other"), previous), identical(requests(), after_failure))
saveRDS(other$X, x)
stopifnot(identical(benchmarks$load("other", refresh = TRUE), other), length(cached()) == 3L,
          identical(benchmarks$catalog(), benchmarks$catalog(root = stage)))

# A catalog-only refresh leaves the cached parts alone.
before_refresh <- requests()
stopifnot(identical(benchmarks$load(refresh = TRUE), benchmarks$catalog(root = stage)),
          identical(benchmarks$load("other"), other),
          identical(requests(), c(before_refresh, "catalog.tsv")))

# Reject a mixed pair and keep the last verified catalog and dataset.
broken <- benchmarks$load()
broken$source_sha256[1L] <- broken$sha256[1L]
write.table(broken, file.path(stage, "catalog.tsv"), sep = "\t", row.names = FALSE)
fails(benchmarks$load(refresh = TRUE), "Inconsistent parts")
writeLines("invalid", file.path(stage, "catalog.tsv"))
fails(benchmarks$load(refresh = TRUE), "Invalid benchmark catalog")
stopifnot(identical(tail(requests(), 1L), "catalog.tsv"))
stopifnot(nrow(benchmarks$catalog()) == 4L, identical(benchmarks$load("other"), other))
