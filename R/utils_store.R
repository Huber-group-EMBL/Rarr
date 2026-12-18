#' Normalize a Zarr array path
#'
#' Taken from https://zarr.readthedocs.io/en/stable/spec/v2.html#logical-storage-paths
#'
#' @param path Character vector of length 1 giving the path to be normalised.
#'
#' @returns A character vector of length 1 containing the normalised path.
#'
#' @importFrom R.utils getAbsolutePath
#'
#' @keywords internal
.normalize_array_path <- function(path) {
  ## we strip the protocol because it gets messed up by the slash removal later
  supported_protocols <- c("http://", "https://", "s3://")
  if (any(startsWith(path, supported_protocols))) {
    root <- supported_protocols[startsWith(path, supported_protocols)]
  } else {
    ## Replace all backward slash ("\\") with forward slash ("/")
    path <- gsub(x = path, pattern = "\\", replacement = "/", fixed = TRUE)
    path <- getAbsolutePath(path, expandTilde = TRUE)
    root <- sub(x = path, "(^[[:alnum:]:.]*/)?(.*)", replacement = "\\1")
  }
  path <- substring(path, nchar(root) + 1L)

  ## Strip any leading "/" characters
  if (startsWith(path, "/")) {
    path <- substring(path, 2L)
  }
  ## Collapse any sequence of more than one "/" character into a single "/"
  path <- gsub(x = path, pattern = "//+", replacement = "/", fixed = FALSE)
  ## The key prefix is then obtained by appending a single "/" character to
  ## the normalized logical path.
  if (endsWith(path, "/")) {
    path <- paste0(root, path)
  } else {
    path <- paste0(root, path, "/")
  }

  return(path)
}

#' Normalize a Zarr node path relative to a store root
#'
#' For arrays accessed through a store (e.g. an icechunk repository), the
#' path is relative to the store root and is not a location on the file
#' system. Only the leading and trailing slashes are removed and consecutive
#' slashes are collapsed. The result is a key prefix ending in "/" (or ""
#' for the store root), mirroring [.normalize_array_path()] so that keys
#' within the node can be joined with `paste0()`.
#'
#' @param path Character vector of length 1 giving the node path to be
#'   normalised.
#'
#' @returns A character vector of length 1 containing the normalised path,
#'   i.e. a key prefix ending in "/" ("" for the store root).
#'
#' @keywords internal
.normalize_node_path <- function(path) {
  if (!is.character(path) || length(path) != 1L) {
    stop("`path` must be a character vector of length 1.", call. = FALSE)
  }
  path <- sub("^/+", "", path)
  path <- gsub("/+", "/", path, fixed = TRUE)
  path <- sub("/+$", "", path)
  if (nzchar(path)) {
    path <- paste0(path, "/")
  }
  return(path)
}

#' Coerce and validate the `store` argument
#'
#' Accepts an `IcechunkStore` or an `IcechunkSession` (in which case its
#' `$store` is used). The `icechunk` package is only a Suggest, so the
#' class names are checked dynamically.
#'
#' @param store An `IcechunkStore` or `IcechunkSession` produced by the
#'   icechunk package, or `NULL`.
#' @param s3_client An S3 client produced by [paws.storage::s3()] for the
#'   same array, or `NULL`.
#'
#' @returns The coerced store, or `NULL` if no store was provided.
#'
#' @keywords internal
.check_store <- function(store, s3_client = NULL) {
  if (is.null(store)) {
    return(NULL)
  }
  if (inherits(store, "IcechunkSession")) {
    store <- store$store
  }
  if (!inherits(store, "IcechunkStore")) {
    stop(
      "`store` must be an `IcechunkStore` or an `IcechunkSession` ",
      "from the icechunk package.",
      call. = FALSE
    )
  }
  return(store)
}

# Prepare a zarr path for reading, either from a store or from the file
# system / S3. With a store, the path is a node path relative to the store
# root, not a location on the file system.
.prepare_store_or_path <- function(zarr_path, s3_client = NULL, store = NULL) {
  store <- .check_store(store)
  if (!is.null(store) && !is.null(s3_client)) {
    stop(
      "Provide either `s3_client` or `store`, not both.",
      call. = FALSE
    )
  }
  if (!is.null(store)) {
    zarr_path <- .normalize_node_path(zarr_path)
    s3_client <- NULL
  } else {
    zarr_path <- .normalize_array_path(zarr_path)
    ## determine if this is a local or S3 array
    s3_client <- s3_client %||% .create_s3_client(path = zarr_path)
  }
  return(list(path = zarr_path, s3_client = s3_client, store = store))
}

#' @importFrom stats setNames
.store_check_exist <- function(
  zarr_array_path,
  files,
  s3_client = NULL,
  store = NULL
) {
  if (!is.null(store)) {
    is_present <- setNames(
      vapply(
        files,
        FUN = function(f) store$exists(paste0(zarr_array_path, f)),
        FUN.VALUE = logical(1L)
      ),
      files
    )
  } else if (is.null(s3_client)) {
    is_present <- setNames(
      file.exists(paste0(zarr_array_path, files, recycle0 = TRUE)),
      files
    )
  } else {
    parse_url <- parse_s3_path(zarr_array_path)
    is_present <- vapply(
      files,
      FUN = function(f) {
        key <- paste0(parse_url$object, f)
        .s3_object_exists(s3_client, parse_url$bucket, key)
      },
      FUN.VALUE = logical(1L)
    )
  }

  return(is_present)
}

# Used in spatialdataR
.store_check_folder_exist <- function(
  zarr_array_path,
  folders,
  s3_client = NULL
) {
  if (is.null(s3_client)) {
    is_present <- setNames(
      dir.exists(paste0(zarr_array_path, folders, recycle0 = TRUE)),
      folders
    )
  } else {
    parse_url <- parse_s3_path(zarr_array_path)
    is_present <- vapply(
      folders,
      FUN = function(f) {
        key <- paste0(parse_url$object, f, "/")
        .s3_folder_exists(s3_client, parse_url$bucket, key)
      },
      FUN.VALUE = logical(1L)
    )
  }
  return(is_present)
}

.store_list <- function(path, recursive, s3_client = NULL) {
  if (is.null(s3_client)) {
    list.files(
      path,
      recursive = recursive,
      include.dirs = TRUE,
      all.files = TRUE,
      no.. = TRUE
    )
  } else {
    # FIXME: recursive is ignored on this branch
    parse_url <- parse_s3_path(path)
    s3_client$list_objects_v2(
      Bucket = parse_url$bucket,
      Prefix = parse_url$object
    )$Contents |>
      vapply(
        FUN = function(x) x$Key,
        FUN.VALUE = character(1L)
      ) |>
      # Convert to relative path within the S3 bucket prefix.
      # According to paws.storage docs, the prefix may or may not be included
      # depending on the bucket type
      sub(paste0("^", parse_url$object), "", x = _)
  }
}

.store_get_bytes <- function(
  path,
  s3_client = NULL,
  s3_bucket = NULL,
  length = NULL,
  store = NULL
) {
  if (!is.null(store)) {
    return(store$get(path))
  }
  if (is.null(s3_client)) {
    # It's faster to calculate the theoretical max chunk size from the
    # data type and chunk dims but it can fail in some pathological cases where
    # the compression algorithm produces a larger output than the input.
    length <- length %||% file.info(path, extra_cols = FALSE)$size
    readBin(con = path, what = "raw", n = length)
  } else {
    s3_client$get_object(
      Bucket = s3_bucket,
      Key = path
    )$Body
  }
}

.store_get_size <- function(path, files, s3_client = NULL, store = NULL) {
  if (!is.null(store)) {
    return(vapply(
      files,
      FUN = function(f) store$getsize(paste0(path, f)),
      FUN.VALUE = numeric(1L)
    ))
  }
  if (is.null(s3_client)) {
    file.info(paste0(path, files), extra_cols = FALSE)$size
  } else {
    NULL
  }
}

#' Read a JSON file from local disk, S3, or a store
#'
#' @param path Full path (local, S3, or relative to the store root) to a
#'   JSON file.
#' @param s3_client An S3 client produced by [paws.storage::s3()], or `NULL`
#'   for local files.
#' @param store An [IcechunkStore][icechunk::IcechunkStore] (or an
#'   [IcechunkSession][icechunk::IcechunkSession]), or `NULL`. When provided,
#'   `path` is interpreted as a key relative to the store root.
#'
#' @returns A list as returned by [jsonlite::read_json()] /
#'   [jsonlite::fromJSON()].
#'
#' @importFrom jsonlite read_json fromJSON
#'
#' @keywords internal
.read_json_file <- function(path, s3_client = NULL, store = NULL) {
  if (!is.null(store)) {
    raw <- .store_get_bytes(path, store = store)
    # simplifyVector = FALSE is used for consistency with read_json(),
    # used on local files.
    return(fromJSON(rawToChar(raw), simplifyVector = FALSE))
  }
  if (!is.null(s3_client)) {
    parsed_url <- parse_s3_path(path)
    s3_object <- s3_client$get_object(
      Bucket = parsed_url$bucket,
      Key = parsed_url$object
    )
    # simplifyVector = FALSE is used for consistency with read_json(),
    # used on local files.
    fromJSON(rawToChar(s3_object$Body), simplifyVector = FALSE)
  } else {
    read_json(path)
  }
}
