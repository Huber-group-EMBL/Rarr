#' Truncate overflow values and warn about bool NA values before writing
#'
#' Applies the two pre-write data checks that are needed identically in both
#' [write_zarr_array()] and [update_zarr_array()]:
#'
#' 1. If the target type is an integer type narrower than R's native
#'    representation (`int8`, `int16`), clamp out-of-range values via
#'    `.restrict_range()`. Floats are not clamped, since `writeBin()`
#'    follows IEEE 754 when narrowing to `float32`, values beyond its range
#'    become `Inf` or `-Inf`.
#' 2. If the target type is `bool`, warn when `x` contains `NA` values (which
#'    the Zarr bool type cannot represent).
#'
#' @param x The R array to be written.
#' @param metadata Array metadata list as returned by [.read_array_metadata()].
#'
#' @returns `x`, possibly with overflow values clamped.
#'
#' @keywords internal
.prepare_write_data <- function(x, metadata) {
  if (.mode_from_datatype(metadata$data_type) == "integer") {
    x <- .restrict_range(
      x,
      data_type = metadata$data_type,
      out_of_range = "clamp",
      warn = TRUE
    )
  }

  if (
    !is.list(metadata$data_type) && metadata$data_type == "bool" && anyNA(x)
  ) {
    warning(
      "Zarr native 'bool' data type does not support NA values. ",
      "NA values will be converted to the FALSE. ",
      "To preserve NA values, use 'uint8' datatype in `write_zarr_array()` and `as.logical()` after reading.",
      call. = FALSE
    )
  }
  if (.mode_from_datatype(metadata$data_type) == "character" && anyNA(x)) {
    warning(
      "Zarr 'string', 'null_terminated_bytes' and 'fixed_length_utf32' ",
      "data types do not support NA values. ",
      "NA values will be converted to empty strings.\n",
      "Use a known mask value (typically, a string absent from your data) to preserve NA values.",
      call. = FALSE
    )
  }
  return(x)
}

.guess_int_size <- function(x, data_type, fill_value, zarr_version) {
  # anyNA() works on NULL fill value as well
  if (anyNA(x) || anyNA(fill_value)) {
    # Lower bitsize types cannot represent NA values.
    return("<i4")
  }
  # FIXME: potential optimization, avoid checking for overflow later if we used
  # this function.
  # suppressWarnings() for empty arrays. We use to exit early for them but we
  # also need to take into account the fill value.
  max_value <- suppressWarnings(as.numeric(max(x)))
  min_value <- suppressWarnings(as.numeric(min(x)))

  max_value <- max(c(max_value, as.numeric(fill_value)))
  min_value <- min(c(min_value, as.numeric(fill_value)))

  # We could enable lower bitsize ints but we gain little since:
  # - they are encoded as int8 unless packbits is used
  # - not all implementations may support them
  # Let's reconsider in the future.
  # We ready, switch lowbits to zarr_version == 3L
  enable_lowbitsize <- FALSE

  int_ranges <- do.call(rbind, INT_TYPES_RANGE)

  if (!enable_lowbitsize) {
    int_ranges <- int_ranges[
      rownames(int_ranges) %notin% c("int2", "int4", "uint2", "uint4"),
    ]
  }

  for (i in seq_len(nrow(int_ranges))) {
    if (
      min_value >= int_ranges[i, "min"] && max_value <= int_ranges[i, "max"]
    ) {
      return(rownames(int_ranges)[i])
    }
  }
}

# https://zarr-specs.readthedocs.io/en/latest/v3/core/index.html#node-names
# It's slightly overzealous to apply everything to v2, but it makes our life
# much easier and follows our 'v3 first' philosophy.
.check_node_name <- function(name, allow_root = FALSE) {
  if (!nzchar(name) && !allow_root) {
    stop(
      "`",
      name,
      "` is not a valid Zarr node name. ",
      "Zarr node names cannot be empty strings.",
      call. = FALSE
    )
  }
  if (grepl("/", name, fixed = TRUE)) {
    stop(
      "`",
      name,
      "` is not a valid Zarr node name. ",
      "Zarr node names cannot contain the '/' character.",
      call. = FALSE
    )
  }
  if (grepl("^[.]+$", name)) {
    stop(
      "`",
      name,
      "` is not a valid Zarr node name. ",
      "Zarr node names cannot contain only the '.' character.",
      call. = FALSE
    )
  }
  if (startsWith(name, "__")) {
    stop(
      "`",
      name,
      "` is not a valid Zarr node name. ",
      "Zarr node names cannot start with '__'.",
      call. = FALSE
    )
  }
  if (name %in% c(METADATA_V2_FILES, METADATA_V3_FILES)) {
    stop(
      "`",
      name,
      "` is a reserved name for Zarr metadata. ",
      "Please provide a different node name.",
      call. = FALSE
    )
  }
}

#' Check whether every element of a chunk equals the fill value
#'
#' Implemented in C so it exits at the first mismatch without allocating.
#'
#' @keywords internal
#' @noRd
.is_all_fill <- function(x, fill) {
  .Call("is_all_fill", x, fill, PACKAGE = "Rarr")
}


.check_chunk_shape <- function(x_dim, chunk_dim) {
  if (length(x_dim) != length(chunk_dim)) {
    stop(
      "The number of dimensions of the chunk (",
      length(chunk_dim),
      ") must equal the number of dimensions of the ",
      "array (",
      length(x_dim),
      "). ",
      "Please check the `chunk_dim` argument.",
      call. = FALSE
    )
  }

  oversized_chunk <- chunk_dim > x_dim
  # One valid use case is empty arrays in anndata.
  zero_dim <- x_dim == 0L

  if (any(oversized_chunk & !zero_dim)) {
    warning(
      "Chunk dimensions are larger than array dimensions. ",
      "This is allowed by the Zarr specification but may lead to inefficient storage and retrieval.\n",
      "In most cases, this is likely to be a mistake. Please check your `chunk_dim` argument.",
      call. = FALSE
    )
  }

  valid_chunk_dim <- chunk_dim > 0L
  if (!all(valid_chunk_dim)) {
    stop(
      "Chunk dimensions must be strictly positive.",
      call. = FALSE
    )
  }

  return(invisible(all(valid_chunk_dim & !(oversized_chunk & !zero_dim))))
}
