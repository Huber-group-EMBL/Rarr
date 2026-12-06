# Fixtures come from Falcon project.
# But I have detected some bugs in this project so take with a grain of salt,
# and double check with zarr-python when they support reshape codec.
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

  # Guess new dimensions
  p <- system.file(
    "extdata",
    "zarr_examples",
    "array-array-codecs",
    "reshape_guess_size.zarr",
    package = "Rarr"
  )
  read_zarr_array(p) |>
    expect_shape(dim = c(8L, 12L)) |>
    expect_no_error() |>
    expect_warning("experimental")
})
