test_that("reading uint2", {
  # Fixture from zarrs
  system.file(
    "extdata",
    "zarr_examples",
    "row-first",
    "int2.zarr",
    package = "Rarr"
  ) |>
    read_zarr_array() |>
    expect_identical(
      matrix(rep(seq.int(-2L, 1L), length.out = 8 * 24), nrow = 8, byrow = TRUE)
    ) |>
    expect_no_error() |>
    expect_no_warning()
})

test_that("uint2 roundtrip", {
  p <- withr::local_tempfile(fileext = ".zarr")
  x <- array(c(seq.int(0L, 3L), seq.int(3L, 0L)), dim = c(2, 5))
  write_zarr_array(x, p, chunk_dim = c(2, 2), data_type = "uint2")
  expect_identical(read_zarr_array(p), x)
})
