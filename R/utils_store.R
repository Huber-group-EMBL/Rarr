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

#' @importFrom stats setNames
.store_check_exist <- function(
  zarr_array_path,
  files,
  s3_client = NULL
) {
  if (is.null(s3_client)) {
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
    keys <- s3_client$list_objects_v2(
      Bucket = parse_url$bucket,
      Prefix = parse_url$object
    )$Contents |>
      vapply(
        FUN = function(x) x$Key,
        FUN.VALUE = character(1L)
      )
    # Convert to relative path within the S3 bucket prefix.
    # According to paws.storage docs, the prefix may or may not be included
    # depending on the bucket type
    has_prefix <- startsWith(keys, parse_url$object)
    keys[has_prefix] <- substring(
      keys[has_prefix],
      nchar(parse_url$object) + 1L
    )
    keys
  }
}

.store_get_bytes <- function(
  path,
  s3_client = NULL,
  s3_bucket = NULL,
  length = NULL
) {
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

.store_get_size <- function(path, files, s3_client = NULL) {
  if (is.null(s3_client)) {
    file.info(paste0(path, files), extra_cols = FALSE)$size
  } else {
    NULL
  }
}

#' Read a JSON file from local disk or S3
#'
#' @param path Full path (local or S3) to a JSON file.
#' @param s3_client An S3 client produced by [paws.storage::s3()], or `NULL`
#'   for local files.
#'
#' @returns A list as returned by [jsonlite::read_json()] /
#'   [jsonlite::fromJSON()].
#'
#' @importFrom jsonlite read_json fromJSON
#'
#' @keywords internal
.read_json_file <- function(path, s3_client = NULL) {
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
