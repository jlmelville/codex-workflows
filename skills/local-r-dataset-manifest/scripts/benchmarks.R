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
    switch(components, full = bundle_basename(name), X = paste0(name, ".x.rds"),
           graph = paste0(name, ".graph.rds"), stop("Expected full, graph or X"))
  }

  # The catalog describes physical files. A full selection needs both parts.
  prepare <- function(directory, full = character(), graph = character(),
                      manifest = dataset_setting("manifest")) {
    overlap <- intersect(full, graph)
    if (length(overlap)) {
      stop("Datasets selected for both full and graph: ", paste(overlap, collapse = ", "))
    }
    rows <- read_manifest(manifest)
    selected <- union(full, graph)
    if (!length(selected)) stop("Specify datasets for full or graph")
    if (!all(selected %in% rows$file)) stop("Unknown dataset selection")
    if (!dir.create(directory, mode = "0700", showWarnings = FALSE)) {
      stop("Choose a new directory under an existing private directory")
    }
    export <- function(name) {
      row <- rows[rows$file == name, , drop = FALSE]
      result <- inspect_row(row, dirname(manifest), keep_bundle = TRUE)
      if (length(result$errors)) stop(name, ": ", paste(result$errors, collapse = ", "))
      obj <- result$bundle
      source_hash <- sha256(row$path)
      save_part <- function(part, value) {
        path <- file.path(directory, filename(name, part))
        saveRDS(value, path)
        if (!identical(readRDS(path), value)) stop("Round trip failed for ", name, " ", part)
        data.frame(
          file = name, components = part, X_nrow = nrow(obj$X), X_ncol = ncol(obj$X),
          nn_k = result$nn_k, bytes = file.size(path), object_bytes = as.numeric(object.size(value)),
          sha256 = sha256(path), source_sha256 = source_hash
        )
      }
      if (!name %in% full) return(save_part("graph", obj[c("Y", "nn")]))
      # A NULL slot preserves list order and any dataset-specific metadata.
      remainder <- obj
      remainder["X"] <- list(NULL)
      rbind(save_part("X", obj$X), save_part("graph", remainder))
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
    # Keep older full-file catalogs readable during a migration.
    for (parts in split(rows, rows$file)) {
      kinds <- parts$components
      if (length(unique(parts$source_sha256)) != 1L ||
          length(unique(parts$X_nrow)) != 1L || length(unique(parts$X_ncol)) != 1L ||
          ("X" %in% kinds && !setequal(kinds, c("X", "graph")))) {
        stop("Inconsistent parts for ", parts$file[1L])
      }
    }
    rows
  }

  local_folder <- function(root) {
    startsWith(root, "/") ||
      (.Platform$OS.type == "windows" && grepl("^[A-Za-z]:[/\\\\]", root))
  }

  cache_for <- function(root) {
    if (local_folder(root)) return(NULL)
    path <- file.path(tools::R_user_dir("codex-workflows", "cache"),
                      "benchmarks", URLencode(root, reserved = TRUE))
    dir.create(path, recursive = TRUE, mode = "0700", showWarnings = FALSE)
    path
  }

  download <- function(root, key, path) {
    if (!nzchar(Sys.which("rclone"))) stop("Install rclone to fetch shared benchmarks")
    src <- file.path(root, key)
    if (system2("rclone", c("copyto", "--", shQuote(src), shQuote(path))) != 0L) {
      stop("Could not fetch ", key)
    }
  }

  catalog <- function(refresh = FALSE, root = dataset_setting("remote")) {
    load_one(root = root, refresh = refresh)
  }

  matches <- function(path, row) {
    isTRUE(file.size(path) == row$bytes) && identical(sha256(path), row$sha256)
  }

  load_one <- function(name = NULL, components = "full", root = dataset_setting("remote"),
                       refresh = FALSE) {
    cache <- cache_for(root)
    current <- file.path(if (is.null(cache)) root else cache, "catalog.tsv")
    path <- current
    if (!is.null(cache) && (refresh || !file.exists(current))) {
      path <- tempfile(tmpdir = cache)
      on.exit(unlink(path))
      download(root, "catalog.tsv", path)
    }
    rows <- read_catalog(path)
    result <- rows
    if (!is.null(name)) {
      parts <- rows[rows$file == name, , drop = FALSE]
      result <- load_parts(name, components, parts, root, cache)
    }

    # Keep the previous catalog and its files until the requested parts are usable.
    if (!identical(path, current) && !file.rename(path, current)) {
      stop("Cannot update benchmark catalog")
    }
    if (!is.null(cache) && !is.null(name)) {
      old <- list.files(cache, pattern = "^(bundle|[a-f0-9]{64})$")
      unlink(file.path(cache, setdiff(old, parts$sha256)))
    }
    result
  }

  load_parts <- function(name, components, parts, root, cache) {
    split_full <- components == "full" && "X" %in% parts$components
    if (!split_full && !components %in% parts$components) {
      stop("No matching bundle. Check the catalog with refresh = TRUE.")
    }

    # Reuse either part. Keep the previous dataset until both new files pass.
    pending <- character()
    on.exit(unlink(unname(pending)))
    read_part <- function(part) {
      row <- parts[parts$components == part, , drop = FALSE]
      key <- filename(name, part)
      read <- function(path) {
        if (part == "full") load_bundle(path, name) else readRDS(path)
      }
      if (is.null(cache)) {
        path <- file.path(root, key)
      } else {
        dest <- file.path(cache, row$sha256)
        if (matches(dest, row)) return(read(dest))
        path <- tempfile(tmpdir = cache)
        pending[dest] <<- path
        download(root, key, path)
      }
      if (!matches(path, row)) stop("Size or SHA-256 mismatch for ", key)
      read(path)
    }
    result <- switch(components,
      full = if (split_full) {
        obj <- read_part("graph")
        obj$X <- read_part("X")
        obj
      } else read_part("full"),
      X = read_part("X"),
      graph = read_part("graph")[c("Y", "nn")]
    )
    if (length(pending) && !all(file.rename(unname(pending), names(pending)))) {
      stop("Cannot update benchmark cache")
    }
    result
  }

  # Publish from the machine with the originals and a local sync folder.
  publish <- function(name = NULL, replace = FALSE, root = dataset_setting("remote"),
                      manifest = dataset_setting("manifest")) {
    if (!local_folder(root) || !dir.exists(root)) stop("Choose an existing local sync folder")
    path <- file.path(root, "catalog.tsv")
    old <- if (file.exists(path)) read_catalog(path)
    rows <- read_manifest(manifest)
    # The catalog pairs each X with a graph. Check both paths without reading the files.
    complete <- old$file[old$components == "X"]
    if (length(complete)) {
      keys <- mapply(filename, old$file, old$components)
      complete <- setdiff(complete, old$file[!file.exists(file.path(root, keys))])
    }
    if (is.null(name)) return(setdiff(rows$file, complete))
    if (!length(name) || !all(name %in% rows$file)) stop("Unknown dataset selection")
    name <- unique(name)
    # Repeated publication is a no-op. Changing an existing source is explicit.
    for (id in intersect(name, old$file)) {
      previous <- old[old$file == id, , drop = FALSE]
      if (!replace && identical(previous$components, "graph")) {
        stop(id, " is graph-only. Use replace = TRUE to publish the full bundle.")
      }
      same <- sha256(rows$path[match(id, rows$file)]) == previous$source_sha256[1L]
      if (!same && !replace) stop(id, " has changed. Use replace = TRUE to correct it.")
      if (same && id %in% complete && !replace) name <- setdiff(name, id)
    }
    if (!length(name)) return(invisible(old))

    stage <- tempfile("benchmarks-")
    on.exit(unlink(stage, recursive = TRUE))
    add <- prepare(stage, full = name, manifest = manifest)
    retained <- if (!is.null(old)) old[!old$file %in% name, ]
    combined <- rbind(retained, add)
    combined <- combined[order(combined$file, combined$components), ]
    write_manifest(combined, file.path(stage, "catalog.tsv"))
    read_catalog(file.path(stage, "catalog.tsv"))

    # Never expose a partial file or advertise a part before it is in place.
    install <- function(key, row = NULL) {
      dest <- file.path(root, key)
      if (!is.null(row) && matches(dest, row)) return()
      tmp <- tempfile(tmpdir = root)
      on.exit(unlink(tmp))
      if (!file.copy(file.path(stage, key), tmp) ||
          (!is.null(row) && !matches(tmp, row)) || !file.rename(tmp, dest)) {
        stop("Could not install ", key)
      }
    }
    keys <- mapply(filename, add$file, add$components)
    for (i in seq_along(keys)) {
      key <- keys[i]
      if (file.exists(file.path(root, key)) && !replace &&
          !matches(file.path(root, key), add[i, ])) {
        stop("Conflicting file: ", key, ". Use replace = TRUE only for an authorized replacement.")
      }
    }
    for (i in seq_along(keys)) install(keys[i], add[i, ])
    install("catalog.tsv")
    invisible(read_catalog(path))
  }

  list(prepare = prepare, publish = publish, catalog = catalog, load = load_one)
})
