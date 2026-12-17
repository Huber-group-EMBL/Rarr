test_that("chunk overlapping the border is written full size", {
  # Spec says:
  # "Chunks at the border of an array always have the full chunk size,
  # even when the array only covers parts of it."
  overhanging_chunk <- withr::local_tempfile(fileext = ".zarr")
  write_zarr_array(
    x = array(1:4, dim = c(2, 2)),
    zarr_array_path = overhanging_chunk,
    chunk_dim = c(10, 10),
    # no compressor so we can easily compute the expected size
    compressor = NULL,
    data_type = "int32",
    zarr_version = 2L
  ) |>
    expect_warning("larger than")
  expect_identical(
    file.info(file.path(overhanging_chunk, "0.0"))$size,
    10 * 10 * 4 # 10x10 chunk of int32 (4 bytes each)
  )
})

test_that("fill value is taken into account when guessing int size", {
  zarr_path <- withr::local_tempfile(fileext = ".zarr")
  m <- matrix(1:60, ncol = 6)
  write_zarr_array(
    m,
    zarr_path,
    chunk_dim = c(5, 5),
    fill_value = NA_integer_
  ) |>
    expect_no_warning()
})
