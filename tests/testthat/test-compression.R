test_that("blosc works with variable length types", {
  blosc_vlen_zarr <- withr::local_tempfile(fileext = ".zarr")

  x <- matrix(
    c("Paris", "London", "Berlin", "Madrid"),
    nrow = 2
  )
  create_empty_zarr_array(
    blosc_vlen_zarr,
    dim = dim(x),
    chunk_dim = c(2, 2),
    data_type = "string",
    compressor = use_blosc()
  )

  expect_no_condition(
    update_zarr_array(blosc_vlen_zarr, x, index = list(1:2, 1:2))
  )

  expect_identical(
    read_zarr_array(blosc_vlen_zarr),
    x
  )
})

test_that("error when setting up compressors with invalid level", {
  expect_error(
    use_blosc(clevel = 30),
    "`clevel` must be an integer between 0 and 9"
  )
  expect_warning(
    use_zstd(level = 30),
    "`level` value is ignored"
  )
})

test_that("has_zstd() returns a single TRUE or FALSE", {
  res <- has_zstd()

  expect_type(res, "logical")
  expect_length(res, 1L)
  expect_false(anyNA(res))
})

test_that("zstd works with checksum TRUE or FALSE", {
  expect_identical(
    read_zarr_array(system.file(
      "extdata",
      "zarr_examples",
      "compression",
      "zstd_v3.zarr",
      package = "Rarr"
    )),
    read_zarr_array(
      system.file(
        "extdata",
        "zarr_examples",
        "compression",
        "zstd_checksum_v3.zarr",
        package = "Rarr"
      )
    )
  )
})

test_that("v3 numcodecs only compression codecs can be read", {
  expect_no_condition(
    read_zarr_array(system.file(
      "extdata",
      "zarr_examples",
      "compression",
      "bzip2_v3.zarr",
      package = "Rarr"
    ))
  )
  expect_no_condition(
    read_zarr_array(system.file(
      "extdata",
      "zarr_examples",
      "compression",
      "lzma_v3.zarr",
      package = "Rarr"
    ))
  )
  expect_no_condition(
    read_zarr_array(system.file(
      "extdata",
      "zarr_examples",
      "compression",
      "zlib_v3.zarr",
      package = "Rarr"
    ))
  )
})

test_that("crc32c", {
  read_zarr_array(system.file(
    "extdata",
    "zarr_examples",
    "compression",
    "crc32c_v3.zarr",
    package = "Rarr"
  )) |>
    expect_identical(array(0L:9L)) |>
    expect_no_error() |>
    expect_no_warning()

  read_zarr_array(system.file(
    "extdata",
    "zarr_examples",
    "compression",
    "crc32c_numcodecs.zarr",
    package = "Rarr"
  )) |>
    expect_identical(array(0L:9L)) |>
    expect_no_error() |>
    expect_no_warning()
})
