CODEC_BYTES_BYTES <- c(
  "blosc",
  "zlib",
  "numcodecs.zlib",
  "gzip",
  "bz2",
  "numcodecs.bz2",
  "lzma",
  "numcodecs.lzma",
  "lz4",
  "numcodecs.lz4",
  "zstd",
  "crc32c",
  "numcodecs.crc32c"
)
CODEC_ARRAY_ARRAY <- c("transpose", "delta", "reshape")
CODEC_ARRAY_BYTES <- c(
  "bytes",
  "vlen-utf8",
  "sharding_indexed",
  "packbits",
  "numcodecs.pcodec"
)

SUPPORTED_V3_TYPES <- list(
  "bool" = list(base_type = "bool", nbytes = 1L, nbits = 1L),
  "int2" = list(base_type = "int", nbytes = 1L, nbits = 2L),
  "int4" = list(base_type = "int", nbytes = 1L, nbits = 4L),
  "int8" = list(base_type = "int", nbytes = 1L, nbits = 8L),
  "int16" = list(base_type = "int", nbytes = 2L, nbits = 16L),
  "int32" = list(base_type = "int", nbytes = 4L, nbits = 32L),
  "int64" = list(base_type = "int", nbytes = 8L, nbits = 64L),
  "uint2" = list(base_type = "uint", nbytes = 1L, nbits = 2L),
  "uint4" = list(base_type = "uint", nbytes = 1L, nbits = 4L),
  "uint8" = list(base_type = "uint", nbytes = 1L, nbits = 8L),
  "uint16" = list(base_type = "uint", nbytes = 2L, nbits = 16L),
  "uint32" = list(base_type = "uint", nbytes = 4L, nbits = 32L),
  "uint64" = list(base_type = "uint", nbytes = 8L, nbits = 64L),
  "float16" = list(base_type = "float", nbytes = 2L, nbits = 16L),
  "float32" = list(base_type = "float", nbytes = 4L, nbits = 32L),
  "float64" = list(base_type = "float", nbytes = 8L, nbits = 64L),
  "bfloat16" = list(base_type = "bfloat", nbytes = 2L, nbits = 16L),
  "string" = list(
    base_type = "string",
    nbytes = NA_integer_,
    nbits = NA_integer_
  )
) |>
  list2env(hash = TRUE, parent = emptyenv())

SUPPORTED_KEY_ENCODINGS <- c(
  "v2",
  "default"
)

METADATA_V2_FILES <- c(
  ".zarray",
  ".zgroup",
  ".zattrs",
  ".zmetadata"
)
METADATA_V3_FILES <- c(
  "zarr.json"
)

# The order in this list is **VERY IMPORTANT** because it determines which
# types are prioritized when determining the smallest fitting integer type
# in `.guess_int_size()`
INT_TYPES_RANGE <- list(
  "uint2" = list(min = 0L, max = 3L),
  "uint4" = list(min = 0L, max = 15L),
  "uint8" = list(min = 0L, max = as.integer(2L^8L - 1L)),
  "uint16" = list(min = 0L, max = as.integer(2L^16L - 1L)),
  "uint32" = list(min = 0L, max = 2L^32L - 1L),
  "uint64" = list(min = 0L, max = 2L^64L - 1L),
  "int2" = list(min = -2L, max = 1L),
  "int4" = list(min = -8L, max = 7L),
  "int8" = list(min = -128L, max = 127L),
  "int16" = list(
    min = as.integer(-2L^(16L - 1L)),
    max = as.integer(2L^(16L - 1L) - 1L)
  ),
  "int32" = list(
    min = -2L^(32L - 1L),
    max = as.integer(2L^(32L - 1L) - 1L)
  ),
  "int64" = list(min = -2L^(64L - 1L), max = 2L^(64L - 1L) - 1L)
)

usethis::use_data(
  SUPPORTED_V3_TYPES,
  CODEC_BYTES_BYTES,
  CODEC_ARRAY_ARRAY,
  CODEC_ARRAY_BYTES,
  METADATA_V2_FILES,
  METADATA_V3_FILES,
  SUPPORTED_KEY_ENCODINGS,
  INT_TYPES_RANGE,
  internal = TRUE,
  overwrite = TRUE
)
