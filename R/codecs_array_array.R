# -- Transpose -------------------
codec_transpose_encode <- function(array, indices = seq_along(dim(array))) {
  # FIXME: we do two copies here (aperm and dim assignment) which can be expensive for large arrays
  inv_indices <- order(indices)
  array <- aperm(array, inv_indices)
  dim(array) <- dim(array)[inv_indices]

  return(array)
}

codec_transpose_decode <- function(array, indices = seq_along(dim(array))) {
  # FIXME: we manually dispatch aperm() to t() but eventually, there should be
  # an aperm.matrix() method.
  # https://bugs.r-project.org/show_bug.cgi?id=19133
  # When this happens, we only have to handle the drop() case.
  to_drop <- dim(array) == 1L

  if (sum(!to_drop) < 2L) {
    # "1D-like" array.
    # R transpose would turn into a column vector, but since Zarr transpose
    # keeps the shape, that's actually identity.
    return(array)
  }

  if (any(to_drop)) {
    final_dim <- dim(array)
    array <- drop(array)
    indices <- order(indices[!to_drop])
  }

  if (is.matrix(array) && all(indices == c(2L, 1L))) {
    dim(array) <- rev(dim(array))
    array <- t(array)
  } else {
    dim(array) <- dim(array)[indices]
    array <- aperm(array, indices)
  }

  # Restore dropped dimensions
  if (any(to_drop)) {
    dim(array) <- final_dim
  }
  return(array)
}

codec_delta_encode <- function(array, data_type) {
  stop(
    "The delta codec has no specification for encoding in Zarr v3, ",
    "so writing is not supported.",
    call. = FALSE
  )
}

codec_delta_decode <- function(array, data_type) {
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
