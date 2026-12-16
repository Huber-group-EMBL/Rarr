#' Read a Zarr array
#'
#' @param zarr_array_path Path to a Zarr array. A character vector of length 1.
#'   This can either be a location on a local file system or the URI to an array
#'   in S3 storage.
#' @param index A list of the same length as the number of dimensions in the
#'   Zarr array.  Each entry in the list provides the indices in that dimension
#'   that should be read from the array.  Setting a list entry to `NULL` will
#'   read everything in the associated dimension.  If this argument is missing
#'   the entirety of the the Zarr array will be read.
#' @param s3_client Object created by [paws.storage::s3()]. Only required for a
#'   file on S3. Leave as `NULL` for a file on local storage.
#' @param store An `IcechunkStore` or an `IcechunkSession` from the
#'   [icechunk](https://github.com/earth-mover/icechunk) package, or `NULL`
#'   (the default). When provided, the array is read from the store.
#'
#' @returns An array with the same number of dimensions as the input array. The
#'   extent of each dimension will correspond to the length of the values
#'   provided to the `index` argument.
#'
#' @details
#' This function makes use of the \pkg{progressr} package to signal progress.
#' For large / complex arrays, users may want to enable the progress bar with
#' [progressr::handlers()].
#'
#'
#' @examples
#'
#' ## Using a local file provided with the package
#' ## This array has 3 dimensions
#' z1 <- system.file("extdata", "zarr_examples", "row-first", "int32.zarr", package = "Rarr")
#'
#' ## read the entire array
#' read_zarr_array(zarr_array_path = z1)
#'
#' ## extract values for first 10 rows, all columns, first slice
#' read_zarr_array(zarr_array_path = z1, index = list(1:10, NULL, 1))
#'
#' \donttest{
#' ## using a Zarr file hosted on Amazon S3
#' ## This array has a single dimension with length 2729077
#' z2 <- "https://noaa-nwm-retro-v2-zarr-pds.s3.amazonaws.com/feature_id/"
#'
#' ## read the entire array
#' read_zarr_array(zarr_array_path = z2)
#'
#' ## read alternating elements
#' read_zarr_array(zarr_array_path = z2, index = list(seq(1, 576, 2)))
#' }
#'
#' @export
read_zarr_array <- function(
  zarr_array_path,
  index,
  s3_client = NULL,
  store = NULL
) {
  args <- .prepare_store_or_path(zarr_array_path, s3_client, store)
  zarr_array_path <- args$path
  s3_client <- args$s3_client
  store <- args$store

  metadata <- .read_array_metadata(
    zarr_array_path,
    s3_client = s3_client,
    store = store
  )

  if (metadata$node_type == "group") {
    stop(
      "The provided path points to a Zarr group, but `read_zarr_array()` can ",
      "only read arrays. Please provide the path to an array within the group.",
      call. = FALSE
    )
  }

  ## if no index provided we will return everything
  if (missing(index)) {
    index <- vector(mode = "list", length = length(metadata$shape))
  }
  index <- check_index(index = index, metadata = metadata)

  metadata$configured_decoders <- .configure_codecs(
    metadata$codecs,
    operation = "decode"
  )

  res <- read_data(zarr_array_path, s3_client, index, metadata, store = store)

  if (!is.null(metadata$dimension_names)) {
    dimnames(res) <- setNames(
      vector("list", length = length(dim(res))),
      metadata$dimension_names
    )
  }

  return(res)
}


read_data <- function(
  zarr_array_path,
  s3_client,
  index,
  metadata,
  store = NULL
) {
  if (!is.null(s3_client)) {
    parsed_s3_url <- parse_s3_path(zarr_array_path)
    bucket <- parsed_s3_url$bucket
    root <- parsed_s3_url$object
  } else {
    bucket <- NULL
    root <- zarr_array_path
  }

  ## precompute, for each chunk, the positions in `index` that belong to it
  chunk_dim <- unlist(metadata$chunk_grid$configuration$chunk_shape)
  chunk_positions <- .chunk_positions_by_chunk(
    index,
    metadata,
    chunk_dim
  )

  reshape_partial_read <- "reshape" %in%
    names(metadata$codecs) &&
    !all(vapply(chunk_positions, function(c) c$full_chunk, logical(1L)))
  if (reshape_partial_read) {
    stop(
      "`reshape` codec is not supported for partial reads.\n",
      "Please open an issue at ",
      "https://github.com/Huber-group-EMBL/Rarr/issues",
      " to request this feature.",
      call. = FALSE
    )
  }

  chunk_names <- names(chunk_positions)

  ## Vectorized check for chunk existence
  chunk_exists <- .store_check_exist(
    zarr_array_path,
    chunk_names,
    s3_client,
    store
  )

  existing_chunks <- chunk_names[chunk_exists]

  # In the DelayedArray framework, we can have integer(0) indices
  # https://github.com/Huber-group-EMBL/Rarr/issues/112
  chunk_paths <- paste0(root, existing_chunks, recycle0 = TRUE)

  chunk_sizes <- .store_get_size(
    zarr_array_path,
    existing_chunks,
    s3_client,
    store
  )

  if (length(chunk_names) == 1L && chunk_exists) {
    # If a single chunk is requested, we can directly return it.
    # This saves us from having to allocate a new array and copy the chunk into it.
    # This is a common scenario in anndata.
    return(.read_single_chunk(
      chunk_name = existing_chunks[1L],
      current_chunk_path = chunk_paths[1L],
      metadata = metadata,
      chunk_dim = chunk_dim,
      s3_client = s3_client,
      s3_bucket = bucket,
      chunk_positions = chunk_positions,
      chunk_size = chunk_sizes[1L],
      store = store
    ))
  }

  ## predefine our array to be populated from the read chunks
  output <- array(metadata$fill_value, dim = lengths(index))

  if (length(existing_chunks) == 0L) {
    return(output)
  }

  # Do not print progress more than 100 times for large number of chunks
  steps <- min(length(existing_chunks), 100L)
  p <- .setup_progressor(steps = steps)
  warnings <- list()

  ## If we attempt to use parallel processing later, we have to change the
  ## approach since we cannot write to `output` in parallel.  For now, we just use a single thread.
  withCallingHandlers(
    {
      for (i in seq_along(existing_chunks)) {
        if (i %% (length(existing_chunks) %/% steps) == 0L) {
          p(sprintf("Reading chunk %s", existing_chunks[i]))
        }
        chunk_and_idx <- .extract_elements(
          # We skip missing chunks here since they will just be filled with the fill value
          # when initializing the consolidated array.
          chunk_name = existing_chunks[i],
          current_chunk_path = chunk_paths[i],
          metadata = metadata,
          chunk_dim = chunk_dim,
          s3_client = s3_client,
          s3_bucket = bucket,
          chunk_positions = chunk_positions,
          chunk_size = chunk_sizes[i],
          store = store
        )
        index_in_result <- chunk_and_idx[[2L]]
        rlang::inject(output[!!!index_in_result] <- chunk_and_idx[[1L]]) # nolint: implicit_assignment_linter.
        # Assigning a list drops the dim attribute so we have to continuously add it again
        dim(output) <- dim(output) %||% lengths(index)
      }
    },
    warning = function(w) {
      warnings <<- c(warnings, list(w)) # nolint: undesirable_operator_linter.
      invokeRestart("muffleWarning")
    }
  )

  for (w in unique(warnings)) {
    warning(w)
  }

  return(output)
}

# Single chunk covering the whole request: no need to allocate and fill an
# output array. Separate function so tests can mock it to detect the shortcut.
.read_single_chunk <- function(...) {
  .extract_elements(...)[[1L]]
}

.extract_elements <- function(
  chunk_name,
  current_chunk_path,
  metadata,
  chunk_dim,
  s3_client,
  s3_bucket,
  chunk_positions,
  chunk_size,
  store = NULL
) {
  ## find elements to select from the chunk and what in the output we replace
  # FIXME: avoid copying chunk_info. Pass only the relevant indexed element.
  chunk_info <- chunk_positions[[chunk_name]]
  index_in_result <- chunk_info$positions
  index_in_chunk <- chunk_info$index_in_chunk
  full_chunk <- chunk_info$full_chunk

  # When we get here, we know the chunk exists, so we can read it without worrying about
  # handling missing.
  raw_chunk <- .store_get_bytes(
    path = current_chunk_path,
    s3_client = s3_client,
    s3_bucket = s3_bucket,
    length = chunk_size,
    store = store
  )

  ## read this chunk
  chunk <- read_chunk(
    chunk_bytes = raw_chunk,
    chunk_dim = chunk_dim,
    decoders = metadata$configured_decoders,
    datatype = metadata$datatype,
    fill_value = metadata$fill_value,
    index_in_chunk = index_in_chunk,
    full_chunk = full_chunk,
    order = metadata$order %||% "C" # order is absent from v3 metadata
  )

  # Extract the required elements from the chunk if not a full read.
  # If a full read, we save an extra copy of the chunk by not subsetting it.
  if (!full_chunk) {
    chunk <- extract_array(chunk, index_in_chunk)
  }
  return(list(chunk, index_in_result))
}

#' Read a single Zarr chunk
#'
#' @param chunk_bytes A raw vector containing the bytes of the chunk to be read.
#' @param chunk_dim The dimensions of the chunk to be read. A numeric vector.
#' @param decoders A list of configured decoders for the array.
#' @param datatype A list describing the datatype of the array.
#'
#' @returns An array containing the decompressed chunk values.
#'
#' @keywords internal
#' @noRd
read_chunk <- function(
  chunk_bytes,
  chunk_dim,
  decoders,
  datatype,
  fill_value,
  index_in_chunk = NULL,
  full_chunk = FALSE,
  order
) {
  # Array -> Array codecs (e.g. transpose) may reorder elements, so the index
  # no longer matches the layout of the decoded bytes.
  # We have to read everything.
  if (length(decoders[["array_array"]]) > 0L) {
    index_in_chunk <- NULL
  }

  # Bytes -> Bytes codecs
  for (codec in decoders[["bytes_bytes"]]) {
    chunk_bytes <- codec(
      bytes = chunk_bytes
    )
  }

  # Bytes -> Array codec. No loop because only one can exist.
  converted_chunk <- decoders[["array_bytes"]][[1L]](
    input = chunk_bytes,
    outer_chunk_dim = chunk_dim,
    datatype = datatype,
    fill_value = fill_value,
    index_in_chunk = index_in_chunk,
    full_chunk = full_chunk,
    order = order
  )

  # Array -> Array codecs
  for (codec in decoders[["array_array"]]) {
    converted_chunk <- codec(converted_chunk)
  }

  return(converted_chunk)
}
