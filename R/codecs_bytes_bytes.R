codec_blosc_decode <- function(bytes, ...) {
  .Call(
    "decompress_chunk_BLOSC",
    bytes,
    PACKAGE = "Rarr"
  )
}

codec_blosc_encode <- function(bytes, ...) {
  compressor_config <- list(...)
  .Call(
    "compress_chunk_BLOSC",
    bytes,
    compressor_config$typesize,
    compressor_config$cname,
    compressor_config$clevel,
    which(
      compressor_config$shuffle == c("noshuffle", "shuffle", "bitshuffle")
    ) -
      1L,
    compressor_config$blocksize,
    PACKAGE = "Rarr"
  )
}

codec_zlib_decode <- codec_gzip_decode <- function(bytes, ...) {
  memDecompress(
    from = bytes,
    type = "gzip",
    asChar = FALSE
  )
}

codec_zlib_encode <- function(bytes, ...) {
  memCompress(
    from = bytes,
    type = "gzip"
  )
}

codec_gzip_encode <- function(bytes, ...) {
  compressor_config <- list(...)
  level <- compressor_config$level
  # memCompress(type = "gzip") only writes the zlib format (RFC 1950), so call
  # zlib directly to write the gzip format (RFC 1952).
  # Might be solved by https://bugs.r-project.org/show_bug.cgi?id=19260.
  .Call("compress_chunk_GZIP", bytes, level, PACKAGE = "Rarr")
}

codec_bz2_decode <- function(bytes, ...) {
  memDecompress(
    from = bytes,
    type = "bzip2",
    asChar = FALSE
  )
}

codec_bz2_encode <- function(bytes, ...) {
  memCompress(
    from = bytes,
    type = "bzip2"
  )
}

codec_lzma_decode <- function(bytes, ...) {
  memDecompress(
    from = bytes,
    type = "xz",
    asChar = FALSE
  )
}

codec_lzma_encode <- function(bytes, ...) {
  memCompress(
    from = bytes,
    type = "xz"
  )
}

#' @importFrom utils tail
codec_lz4_decode <- function(bytes, ...) {
  # numcodecs docs says:
  # The compressed output includes a 4-byte header storing the original size
  # of the decompressed data as a little-endian 32-bit integer.
  buffer_size <- readBin(bytes, "integer", n = 1L, size = 4L, endian = "little")
  .Call(
    "decompress_chunk_LZ4",
    bytes[5L:length(bytes)],
    buffer_size,
    PACKAGE = "Rarr"
  )
}

codec_lz4_encode <- function(bytes, ...) {
  ## numpy stores the original size of the buffer in the first 4 bytes after
  ## compression. We should do that too for compatibility
  c(
    writeBin(length(bytes), raw(), size = 4L, endian = "little"),
    .Call("compress_chunk_LZ4", bytes, PACKAGE = "Rarr")
  )
}

codec_zstd_custom_decode <- function(bytes, ...) {
  .Call(
    "decompress_chunk_ZSTD",
    bytes,
    PACKAGE = "Rarr"
  )
}

codec_zstd_custom_encode <- function(bytes, ...) {
  compressor_config <- list(...)
  .Call(
    "compress_chunk_ZSTD",
    bytes,
    as.integer(compressor_config$level),
    PACKAGE = "Rarr"
  )
}

codec_zstd_decode <- function(bytes, ...) {
  memDecompress(bytes, type = "zstd", asChar = FALSE)
}

codec_zstd_encode <- function(bytes, ...) {
  memCompress(bytes, type = "zstd")
}

codec_numcodecs.crc32c_validate <- codec_crc32c_validate <- function(config) {
  if (!requireNamespace("digest", quietly = TRUE)) {
    stop(
      "The 'crc32c' codec requires the 'digest' package. Please install it.",
      call. = FALSE
    )
  }
}

codec_crc32c_decode <- function(bytes, ...) {
  # NOTE: digest docs say:
  # > For crc32c, the portable (i.e. non-hardware accelerated) version from
  # > Google is used.
  # If we want hardware-accelerated CRC32C, we may need to vendor it.
  len <- length(bytes)
  checksum <- bytes[seq.int(from = len, by = -1L, length.out = 4L)]
  content <- bytes[seq.int(1L, len - 4L)]
  if (
    !identical(
      digest::digest(content, algo = "crc32c", serialize = FALSE, raw = TRUE),
      checksum
    )
  ) {
    stop("CRC32C checksum mismatch.")
  }
  return(content)
}

codec_crc32c_encode <- function(bytes, ...) {
  # NOTE: digest docs say:
  # > For crc32c, the portable (i.e. non-hardware accelerated) version from
  # > Google is used.
  # If we want hardware-accelerated CRC32C, we may need to vendor it.
  checksum <- digest::digest(
    bytes,
    algo = "crc32c",
    serialize = FALSE,
    raw = TRUE
  ) |>
    rev()
  return(c(bytes, checksum))
}
