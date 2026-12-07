test_that("read array with reshape codec", {
  p <- system.file(
    "extdata",
    "zarr_examples",
    "array-array-codecs",
    "reshape.zarr",
    package = "Rarr"
  )
  read_zarr_array(p) |>
    expect_identical(matrix(
      seq.int(1L, by = 3L, length.out = 48L),
      byrow = TRUE,
      nrow = 8L,
      ncol = 6L
    )) |>
    expect_no_error() |>
    expect_warning("experimental")
})

test_that("partial chunk reads not supported with reshape codec", {
  p <- system.file(
    "extdata",
    "zarr_examples",
    "array-array-codecs",
    "reshape.zarr",
    package = "Rarr"
  )
  expect_error(
    read_zarr_array(p, index = list(1:2, 1:2)),
    "`reshape` codec is not supported for partial reads."
  ) |>
    expect_warning("experimental")
})
