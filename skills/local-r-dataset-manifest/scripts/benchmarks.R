# Source this file to use the shared collection without loading a startup profile.
benchmarks <- local({
  scripts <- Filter(Negate(is.null), lapply(sys.frames(), function(f) f$ofile))
  here <- dirname(scripts[[length(scripts)]])
  source(file.path(here, "validate_manifest.R"), local = TRUE)

  sha256 <- function(path) {
    if (getRversion() >= "4.5.0") return(unname(tools::sha256sum(path)))

    # On older R, use the same Python 3 required for settings.
    code <- 'import hashlib, sys
h = hashlib.sha256()
with open(sys.argv[1], "rb") as f:
    for block in iter(lambda: f.read(1048576), b""):
        h.update(block)
print(h.hexdigest())'
    digest <- system2("python3", c("-I", "-c", shQuote(code), shQuote(path)), stdout = TRUE)
    if (!is.null(attr(digest, "status")) || length(digest) != 1L) {
      stop("Cannot compute SHA-256 for ", path)
    }
    digest
  }

  filename <- function(name, components) {
    if (!grepl("^[A-Za-z0-9][A-Za-z0-9_.-]*$", name)) stop("Invalid dataset name")
    switch(components, full = bundle_basename(name), graph = paste0(name, ".graph.rds"),
           stop("Expected full or graph"))
  }

  # Only the requested data and portable metadata leave the collection.
  prepare <- function(directory, full = character(), graph = character(),
                      manifest = dataset_setting("manifest")) {
    rows <- read_manifest(manifest)
    selected <- union(full, graph)
    if (!length(selected)) stop("Specify datasets for full or graph")
    if (anyDuplicated(rows$file) || !all(selected %in% rows$file)) {
      stop("Unknown or ambiguous dataset selection")
    }
    if (!dir.create(directory, mode = "0700", showWarnings = FALSE)) {
      stop("Choose a new directory under an existing private directory")
    }
    export <- function(name) {
      row <- rows[rows$file == name, , drop = FALSE]
      result <- inspect_row(row, dirname(manifest), keep_bundle = TRUE)
      if (length(result$errors)) stop(name, ": ", paste(result$errors, collapse = ", "))
      obj <- result$bundle
      source_hash <- sha256(row$path)
      save_part <- function(part) {
        path <- file.path(directory, filename(name, part))
        value <- if (part == "graph") obj[c("Y", "nn")] else obj
        if (part == "graph") {
          saveRDS(value, path)
        } else if (!file.copy(row$path, path, copy.mode = FALSE)) {
          stop("Could not copy ", name)
        }
        digest <- sha256(path)
        if (part == "full" && digest != source_hash) stop("Copy mismatch for ", name)
        data.frame(
          file = name, components = part, X_nrow = nrow(obj$X), X_ncol = ncol(obj$X),
          nn_k = result$nn_k, bytes = file.size(path), object_bytes = as.numeric(object.size(value)),
          sha256 = digest, source_sha256 = source_hash
        )
      }
      rbind(if (name %in% full) save_part("full"), if (name %in% graph) save_part("graph"))
    }
    catalog <- do.call(rbind, lapply(selected, export))
    write_manifest(catalog, file.path(directory, "catalog.tsv"))
    invisible(catalog)
  }

  read_catalog <- function(path) {
    rows <- read.delim(path, colClasses = "character", na.strings = character())
    counts <- c("X_nrow", "X_ncol", "nn_k", "bytes", "object_bytes")
    fields <- c("file", "components", counts, "sha256", "source_sha256")
    if (!nrow(rows) || !identical(names(rows), fields) ||
        anyDuplicated(rows[c("file", "components")]) ||
        !all(grepl("^[a-f0-9]{64}$", c(rows$sha256, rows$source_sha256)))) {
      stop("Invalid benchmark catalog")
    }
    for (field in counts) {
      v <- as.numeric(rows[[field]])
      if (any(!is.finite(v) | v < 1 | v != floor(v))) stop("Invalid ", field)
      rows[[field]] <- v
    }
    if (any(rows$nn_k != neighbor_count)) stop("Unexpected graph width")
    mapply(filename, rows$file, rows$components)
    rows
  }

  # Keep the catalog and one verified bundle per remote. A mounted collection
  # already has its own storage, so read it in place.
  retrieve <- function(root, key, read, refresh = FALSE, digest = NULL) {
    src <- file.path(root, key)
    matches <- function(path) is.null(digest) || sha256(path) == digest
    verified <- function(path) {
      if (!matches(path)) stop("SHA-256 mismatch for ", key)
      read(path)
    }
    drive <- .Platform$OS.type == "windows" && grepl("^[A-Za-z]:[/\\\\]", root)
    if (startsWith(root, "/") || drive) return(verified(src))
    cache <- file.path(tools::R_user_dir("codex-workflows", "cache"),
                       "benchmarks", URLencode(root, reserved = TRUE))
    dir.create(cache, recursive = TRUE, mode = "0700", showWarnings = FALSE)
    path <- file.path(cache, if (is.null(digest)) key else "bundle")
    if (!refresh && file.exists(path) && matches(path)) return(read(path))
    tmp <- tempfile(tmpdir = cache)
    on.exit(unlink(tmp))
    if (!nzchar(Sys.which("rclone"))) stop("Install rclone to fetch shared benchmarks")
    if (system2("rclone", c("copyto", "--", shQuote(src), shQuote(tmp))) != 0L) {
      stop("Could not fetch ", key)
    }
    value <- verified(tmp)
    if (!file.rename(tmp, path)) stop("Cannot update benchmark cache")
    value
  }

  catalog <- function(refresh = FALSE, root = dataset_setting("remote")) {
    retrieve(root, "catalog.tsv", read_catalog, refresh)
  }

  load_one <- function(name = NULL, components = "full", root = dataset_setting("remote"),
                       refresh = FALSE) {
    rows <- catalog(refresh = refresh, root = root)
    if (is.null(name)) return(rows)
    row <- rows[rows$file == name & rows$components == components, , drop = FALSE]
    if (nrow(row) != 1L) stop("No matching bundle. Check the catalog with refresh = TRUE.")
    key <- filename(name, components)
    read <- function(path) {
      if (!isTRUE(file.size(path) == row$bytes)) stop("Size mismatch for ", key)
      if (components == "graph") readRDS(path) else load_bundle(path, name)
    }
    retrieve(root, key, read, digest = row$sha256)
  }

  list(prepare = prepare, catalog = catalog, load = load_one)
})
