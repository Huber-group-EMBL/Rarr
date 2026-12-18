# -- Transpose -------------------
codec_transpose_encode <- function(array, order = seq_along(dim(array))) {
  aperm(array, unlist(order) + 1L)
}

codec_transpose_decode <- function(array, order = seq_along(dim(array))) {
  # base:: prefix because the var name (taken from the codec config) shadows
  # the order() function in the global environment.
  aperm(array, base::order(unlist(order) + 1L))
}

codec_delta_validate <- function(dtype, ...) {
  dt <- parse_npy_datatype(dtype)
  if (dt$base_type %notin% c("int", "uint")) {
    stop(
      "Delta codec only supports integer types.\n",
      "If you need support for other types, please open an issue at ",
      "https://github.com/Huber-group-EMBL/Rarr/issues.",
      call. = FALSE
    )
  }
}

codec_delta_encode <- function(array, dtype, ...) {
  stop(
    "The delta codec has no specification for encoding in Zarr v3, ",
    "so writing is not supported.",
    call. = FALSE
  )
}

codec_delta_decode <- function(array, dtype, ...) {
  dt <- parse_npy_datatype(dtype)
  data_type <- .convert_dtype_version(
    dt$base_type,
    dt$nbytes,
    dt$endian,
    2L,
    3L
  )
  if (length(dim(array)) > 1L) {
    # FIXME: this requires solving the mess with C/F arrays first
    stop(
      "Delta codec only supports 1D arrays for now.\n",
      "If you need support for higher-dimensional arrays, ",
      "please open an issue at ",
      "https://github.com/Huber-group-EMBL/Rarr/issues.",
      call. = FALSE
    )
  }
  # as.numeric to avoid integer overflow during cumsum
  res <- cumsum(as.numeric(array))
  if (
    data_type %in% c("int64", "uint64") && max(abs(res), na.rm = TRUE) > 2L^53L
  ) {
    warning(
      "Delta decoding of '",
      data_type,
      "' data exceeded 2^53; R doubles cannot represent these values ",
      "exactly, so the result may be incorrect.",
      call. = FALSE
    )
  }
  res <- .restrict_range(
    res,
    data_type = data_type,
    out_of_range = "wrap",
    warn = FALSE
  )

  storage.mode(res) <- switch(
    data_type,
    "uint32" = ,
    "uint64" = ,
    "int64" = if (max(abs(res), na.rm = TRUE) > .Machine$integer.max) {
      "double"
    } else {
      "integer"
    },
    "integer"
  )
  dim(res) <- dim(array)
  return(res)
}

codec_reshape_validate <- function(shape) {
  warning(
    "Support for this codec is experimental, ",
    "and it hasn't been thoroughly validated against other implementations.",
    "\nPlease open an issue at ",
    "https://github.com/Huber-group-EMBL/Rarr/issues",
    " if you encounter any problems.",
    call. = FALSE
  )
  list_element <- vapply(shape, is.list, logical(1L))
  if (sum(unlist(shape[!list_element]) == -1L) > 1L) {
    stop(
      "-1 can appear at most once in reshape configuration",
      call. = FALSE
    )
  }
  if (is.unsorted(unlist(shape[list_element]), strictly = TRUE)) {
    stop(
      "Reshape configuration must be sorted in ascending order",
      call. = FALSE
    )
  }
}

codec_reshape_encode <- function(array, shape) {
  stop(
    "The reshape codec is not yet implemented for encoding.\n",
    "Please open an issue at ",
    "https://github.com/Huber-group-EMBL/Rarr/issues ",
    "to request this feature.",
    call. = FALSE
  )
}

codec_reshape_decode <- function(array, shape) {
  size <- vector("integer", length(shape))
  list_element <- vapply(shape, is.list, logical(1L))
  size[!list_element] <- unlist(shape[!list_element])
  size[list_element] <- vapply(
    which(list_element),
    function(x) {
      prod(dim(array)[unlist(shape[[x]]) + 1L])
    },
    FUN.VALUE = numeric(1L)
  )
  if (any(size == -1L)) {
    size[size == -1L] <- prod(dim(array)) / prod(size[size != -1L])
  } else if (prod(size) != prod(dim(array))) {
    # Needs to happen here because of variable size chunks possibility
    stop(
      "Reshape configuration does not match the total number of elements in the array",
      call. = FALSE
    )
  }

  dim(array) <- size
  return(array)
}

codec_scale_offset_encode <- function(array, scale = 1L, offset = 0L) {
  stop(
    "The scale-offset codec is not yet implemented for encoding.\n",
    "Please open an issue at ",
    "https://github.com/Huber-group-EMBL/Rarr/issues ",
    "to request this feature.",
    call. = FALSE
  )
  # The problem is to ensure we don't write values that would exceed the range
  # of the target data type or produce non-integer results for integer arrays.
  # In other words, we need to know the target datatype when getting here.
}

codec_scale_offset_decode <- function(array, scale = 1L, offset = 0L) {
  # zarr-python at least (what about others??) refuses to write a value that
  # exceeds the possible range, or a value that would produce non-integer
  # results, for integer arrays.
  res <- (array / scale) + offset
  if (is.integer(array) && max(res) <= .Machine$integer.max) {
    # The division converts to double, even if the result is an integer value.
    # FIXME: Also coerce to integer if array was an out of bounds "integer"
    # array stored as double which is now back into integer range?
    type(res) <- "integer"
  }
  return(res)
}

# The following are not actual array-array codecs, but they could be in the
# future.
# For now, they can at least be re-used across places
.restrict_range <- function(
  array,
  data_type = NULL,
  out_of_range = c("clamp", "wrap"),
  warn = TRUE
) {
  out_of_range <- match.arg(out_of_range)
  type_range <- INT_TYPES_RANGE[[data_type]]
  max_value <- type_range[["max"]]
  min_value <- type_range[["min"]]

  # Fast path: min()/max() avoid allocating logical vectors. All-NA input
  # gives Inf/-Inf (with a warning) and correctly takes the early return.
  has_positive_overflow <- suppressWarnings(max(array, na.rm = TRUE)) >
    max_value
  has_negative_overflow <- suppressWarnings(min(array, na.rm = TRUE)) <
    min_value

  if (has_positive_overflow) {
    positive_overflow <- array > max_value
    .warn(
      "Some values in 'x' are too large to be represented by the ",
      "specified data type and will be truncated to the type range ",
      "(max: ",
      format(max_value),
      ")",
      warn = warn
    )
    if (out_of_range == "wrap") {
      array[positive_overflow] <- (array[positive_overflow] - min_value) %%
        (max_value - min_value + 1L) +
        min_value
    }
    if (out_of_range == "clamp") {
      array[positive_overflow] <- max_value
    }
  }
  if (has_negative_overflow) {
    negative_overflow <- array < min_value
    .warn(
      "Some values in 'x' are too small to be represented by the ",
      "specified data type and will be truncated to the type range ",
      "(min: ",
      format(min_value),
      ")",
      warn = warn
    )
    if (out_of_range == "wrap") {
      array[negative_overflow] <- (array[negative_overflow] - min_value) %%
        (max_value - min_value + 1L) +
        min_value
    }
    if (out_of_range == "clamp") {
      array[negative_overflow] <- min_value
    }
  }
  return(array)
}
