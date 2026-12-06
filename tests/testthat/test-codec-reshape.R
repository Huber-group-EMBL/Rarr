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
