test_that("reading delta codec is supported", {
  delta_example <- system.file(
    "extdata",
    "zarr_examples",
    "array-array-codecs",
    "delta.zarr",
    package = "Rarr"
  )
  res <- read_zarr_array(delta_example) |>
    expect_no_condition()
  expect_identical(
    res,
    array(c(1L, 2L, 3L, 4L, 1L, 0L, 3L, 4L, 2L, 4L, 5L))
  )
})

test_that("delta decode wraps around on overflow", {
  expect_identical(
    codec_delta_decode(array(c(200, 100, 10)), data_type = "uint8"),
    array(c(200L, 44L, 54L))
  )
  expect_identical(
    codec_delta_decode(array(c(100, 100, 100)), data_type = "int8"),
    array(c(100L, -56L, 44L))
  )
  expect_identical(
    codec_delta_decode(array(c(-100, -100, -100)), data_type = "int8"),
    array(c(-100L, 56L, -44L))
  )
})
