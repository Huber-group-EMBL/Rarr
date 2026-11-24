#' @keywords internal
check_index <- function(index, metadata) {
  index_len <- length(index)
  shape <- metadata$shape
  ## check we have the correct number of dimensions
  if (index_len != length(shape)) {
    stop(
      "The number of dimensions provided to `index` (",
      index_len,
      ") does ",
      "not match the number of dimensions of the array (",
      length(shape),
      "). Please check the `index` argument.",
      call. = FALSE
    )
  }

  ## If any dimensions are NULL transform into the entirety of that dimension
  ## Otherwise check provided indices are valid
  failed <- rep_len(FALSE, index_len)
  for (i in seq_len(index_len)) {
    if (is.null(index[[i]])) {
      index[[i]] <- seq_len(shape[[i]])
    } else if (
      length(index[[i]]) > 0L &&
        (min(index[[i]]) < 1L || max(index[[i]]) > shape[[i]]) ||
        # Converting to integer and checking for equality doesn't work here
        # because large integers are stored as doubles but still valid index
        # values.
        !is_integerish(index[[i]])
    ) {
      failed[i] <- TRUE
    }
  }

  if (any(failed)) {
    stop(
      "Invalid indices for dimension(s) ",
      paste(which(failed), collapse = " & "),
      " are out of range. ",
      "Each dimension of `index` must contain integerish values between ",
      "1 and the size of that dimension of the array (",
      toString(shape),
      ").",
      call. = FALSE
    )
  }

  return(index)
}

#' Subset extraction for an array with a variable number of dimensions.
#'
#' @param x Array to extract from.
#' @param idx List of index vectors, one per dimension.
#'
#' @returns The extracted sub-array (with `drop = FALSE`).
#'
#' @keywords internal
.extract_chunk <- function(x, idx) {
  # FIXME: use the extract_array() method instead of this?
  if (inherits(x, "DelayedArray")) {
    return(DelayedArray::extract_array(x, idx))
  }
  # do.call() has the same performance if we ever need to drop rlang dependency
  # but this is more aesthetically pleasing and rlang is likely to always be
  # somewhere in the dependency tree.
  rlang::inject(x[!!!idx, drop = FALSE])
}

.parse_datatype_v3 <- function(typestr) {
  if (is.list(typestr)) {
    if (typestr$name == "fixed_length_utf32") {
      return(list(
        base_type = "unicode",
        nbytes = typestr$configuration$length_bytes
      ))
    }
    if (typestr$name == "null_terminated_bytes") {
      return(list(
        base_type = "string",
        nbytes = typestr$configuration$length_bytes
      ))
    }
    if (typestr$name == "struct") {
      internal_types <- lapply(typestr$configuration$fields, function(field) {
        if (
          is.list(field$data_type) &&
            field$data_type$name %in% c("struct", "structured")
        ) {
          stop(
            "Nested structured data types are not supported.\n",
            "Please open an issue at ",
            "https://github.com/Huber-group-EMBL/Rarr/issues to request support.",
            call. = FALSE
          )
        }
        .parse_datatype_v3(field$data_type)
      })
      return(
        list(
          base_type = vapply(
            internal_types,
            `[[`,
            "base_type",
            FUN.VALUE = character(1L)
          ),
          nbytes = vapply(
            internal_types,
            `[[`,
            "nbytes",
            FUN.VALUE = integer(1L)
          )
        )
      )
    }
    if (typestr$name == "structured") {
      internal_types <- lapply(typestr$configuration$fields, function(field) {
        if (
          is.list(field$data_type) &&
            field$data_type$name %in% c("struct", "structured")
        ) {
          stop(
            "Nested structured data types are not supported.\n",
            "Please open an issue at ",
            "https://github.com/Huber-group-EMBL/Rarr/issues to request support.",
            call. = FALSE
          )
        }
        .parse_datatype_v3(field[[2L]])
      })
      return(
        list(
          base_type = vapply(
            internal_types,
            `[[`,
            "base_type",
            FUN.VALUE = character(1L)
          ),
          nbytes = vapply(
            internal_types,
            `[[`,
            "nbytes",
            FUN.VALUE = integer(1L)
          )
        )
      )
    }
    # nocov start
    stop(
      "Unsupported data type: ",
      typestr$name,
      ". ",
      "Supported types are: ",
      toString(names(SUPPORTED_V3_TYPES)),
      ". ",
      "Please open an issue at ",
      "https://github.com/Huber-group-EMBL/Rarr/issues if you need support ",
      "for this type.",
      call. = FALSE
    )
    # nocov end
  }

  entry <- SUPPORTED_V3_TYPES[[typestr]]
  if (is.null(entry)) {
    # nocov start
    stop(
      "Unsupported data type: ",
      typestr,
      ". ",
      "Supported types are: ",
      toString(names(SUPPORTED_V3_TYPES)),
      ". ",
      "Please open an issue at ",
      "https://github.com/Huber-group-EMBL/Rarr/issues if you need support ",
      "for this type.",
      call. = FALSE
    )
    # nocov end
  }
  return(list(
    base_type = entry$base_type,
    nbytes = entry$nbytes
  ))
}

is_integerish <- function(x) {
  .Call("is_integerish", x)
}

.mode_from_datatype <- function(data_type) {
  if (is.list(data_type)) {
    mode <- switch(
      data_type$name,
      "fixed_length_utf32" = "character",
      "null_terminated_bytes" = "character",
      "struct" = "list",
      "structured" = "list"
    )
  } else {
    mode <- switch(
      data_type,
      "bool" = "logical",
      "int8" = "integer",
      "int16" = "integer",
      "int32" = "integer",
      "int64" = "integer",
      "uint8" = "integer",
      "uint16" = "integer",
      "uint32" = "integer",
      "uint64" = "integer",
      "bfloat16" = "double",
      "float16" = "double",
      "float32" = "double",
      "float64" = "double",
      "string" = "character"
    )
  }
  return(mode)
}

int64_to_uint64 <- function(x) {
  x[!is.na(x) & x < 0L] <- x[!is.na(x) & x < 0L] + 2L^64L
  return(x)
}
