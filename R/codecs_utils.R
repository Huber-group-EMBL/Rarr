#' Convert the metadata `codecs` elements into functions
#'
#' @param codecs A list containing the Zarr v3 codecs
#' @param operation One of "encode" or "decode"
#'
#' @returns A list of 3 lists containing functions:
#' - `bytes_bytes_codecs`: functions to encode/decode raw bytes
#' - `array_array_codecs`: functions to encode/decode R arrays
#' - `array_bytes_codecs`: functions to encode/decode between R arrays and raw bytes
#'
#' @keywords internal
#' @noRd
.configure_codecs <- function(codecs, operation = c("encode", "decode")) {
  codecs_names <- names(codecs)
  operation <- match.arg(operation)

  unsupported_codecs <- setdiff(
    codecs_names,
    c(CODEC_ARRAY_ARRAY, CODEC_ARRAY_BYTES, CODEC_BYTES_BYTES)
  )
  if (length(unsupported_codecs) > 0L) {
    stop(
      "The following codecs are not supported: ",
      toString(unsupported_codecs),
      ". ",
      "Please open an issue requesting support at ",
      "https://github.com/Huber-group-EMBL/Rarr/issues.",
      call. = FALSE
    )
  }

  array_array_codecs <- which(codecs_names %in% CODEC_ARRAY_ARRAY)
  array_bytes_codecs <- which(codecs_names %in% CODEC_ARRAY_BYTES)
  bytes_bytes_codecs <- which(codecs_names %in% CODEC_BYTES_BYTES)

  if (length(array_bytes_codecs) != 1L) {
    stop(
      "A Zarr array must define exactly one 'array-bytes' codec (",
      toString(CODEC_ARRAY_BYTES),
      "), but found ",
      length(array_bytes_codecs),
      " in the array metadata: ",
      toString(array_bytes_codecs),
      call. = FALSE
    )
  }

  if (
    is.unsorted(c(array_array_codecs, array_bytes_codecs, bytes_bytes_codecs))
  ) {
    stop(
      "The codecs are not in the expected order.",
      call. = FALSE
    )
  }

  if (operation == "decode") {
    array_array_codecs <- rev(array_array_codecs)
    bytes_bytes_codecs <- rev(bytes_bytes_codecs)
  }

  if (
    any(
      c("crc32c", "numcodecs.crc32c") %in% codecs_names[bytes_bytes_codecs]
    ) &&
      !requireNamespace("digest", quietly = TRUE)
  ) {
    stop(
      "The 'crc32c' codec requires the 'digest' package. Please install it.",
      call. = FALSE
    )
  }

  ## Validation
  ## TODO: add this for all codecs.
  for (i in which(codecs_names %in% c("reshape", "packbits", "delta"))) {
    candidate_codec <- codecs_names[[i]]
    cfg <- codecs[[i]]$configuration %||% list()
    func_name <- paste("codec", candidate_codec, "validate", sep = "_")
    do.call(func_name, cfg)
  }

  array_array_env <- list()
  array_bytes_env <- list()
  bytes_bytes_env <- list()

  for (i in array_array_codecs) {
    candidate_codec <- codecs_names[[i]]
    cfg <- codecs[[i]]$configuration
    func_name <- paste(
      "codec",
      candidate_codec,
      operation,
      sep = "_"
    )
    array_array_env[[length(array_array_env) + 1L]] <- Partial_with_splicing(
      func_name,
      !!!cfg
    )
    names(array_array_env)[length(array_array_env)] <- candidate_codec
  }

  if (codecs_names[[array_bytes_codecs]] == "sharding_indexed") {
    cfg <- codecs[[array_bytes_codecs]]$configuration
    inner_codecs <- cfg$codecs
    inner_codecs <- inner_codecs |>
      setNames(vapply(
        inner_codecs,
        function(x) x$name,
        FUN.VALUE = character(1L)
      ))
    configured_inner_codecs <- .configure_codecs(
      inner_codecs,
      operation = operation
    )
    codecs[[
      array_bytes_codecs
    ]]$configuration$configured_inner_codecs <- configured_inner_codecs
    index_codecs <- cfg$index_codecs
    index_codecs <- index_codecs |>
      setNames(vapply(
        index_codecs,
        function(x) x$name,
        FUN.VALUE = character(1L)
      ))
    configured_index_codecs <- .configure_codecs(
      index_codecs,
      operation = operation
    )
    codecs[[
      array_bytes_codecs
    ]]$configuration$configured_index_codecs <- configured_index_codecs
  }

  # No loop here since there is always a single array_bytes codec
  array_bytes_name <- codecs_names[[array_bytes_codecs]]
  cfg <- codecs[[array_bytes_codecs]]$configuration
  func_name <- paste("codec", array_bytes_name, operation, sep = "_")
  array_bytes_env[[array_bytes_name]] <- Partial_with_splicing(
    func_name,
    !!!cfg
  )

  # Compressors
  for (i in bytes_bytes_codecs) {
    candidate_codec <- codecs_names[[i]]
    cfg <- codecs[[i]]$configuration
    # Aliases
    candidate_codec <- switch(
      candidate_codec,
      "numcodecs.lz4" = "lz4",
      "numcodecs.zlib" = "zlib",
      "numcodecs.bz2" = "bz2",
      "numcodecs.lzma" = "lzma",
      "numcodecs.crc32c" = "crc32c",
      "zstd" = if (has_zstd()) {
        "zstd"
      } else {
        "zstd_custom"
      },
      candidate_codec
    )
    if (candidate_codec == "zstd_custom") {
      w <- warningCondition(
        paste0(
          "Rarr now relies on the base R `memCompress()` and `memDecompress()` ",
          "functions for zstd with the expectation it is available everywhere. ",
          "If you are seeing this warning, it means your R installation does ",
          "not have zstd support. Please report at ",
          "https://github.com/Huber-group-EMBL/Rarr/issues.\n",
          "If no reports are received, this support will be removed in a ",
          "future release.\n",
          "You can silence this warning by setting ",
          "`globalCallingHandlers(RarrZstdMissingWarning = ",
          "function(w) invokeRestart(\"muffleWarning\"))`."
        ),
        class = "RarrZstdMissingWarning"
      )
      warning(w)
    }
    func_name <- paste(
      "codec",
      candidate_codec,
      operation,
      sep = "_"
    )
    bytes_bytes_env[[length(bytes_bytes_env) + 1L]] <- Partial_with_splicing(
      func_name,
      !!!cfg
    )
    names(bytes_bytes_env)[length(bytes_bytes_env)] <- candidate_codec
  }

  return(
    list(
      array_array = array_array_env,
      array_bytes = array_bytes_env,
      bytes_bytes = bytes_bytes_env
    )
  )
}
