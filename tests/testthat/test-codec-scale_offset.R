test_that("read scale_offset roundtrip", {
  system.file(
    "extdata",
    "zarr_examples",
    "array-array-codecs",
    "scale_offset_v3.zarr",
    package = "Rarr"
  ) |>
    read_zarr_array() |>
    expect_identical(array(0L:9L)) |>
    expect_no_warning() |>
    expect_no_error()
})
