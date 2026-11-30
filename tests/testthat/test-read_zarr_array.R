test_that("read_zarr_array() gives an informative error on v3 groups", {
  zarr_group <- withr::local_tempdir(fileext = ".zarr")

  jsonlite::write_json(
    list(
      zarr_format = 3L,
      node_type = "group"
    ),
    file.path(zarr_group, "zarr.json"),
    auto_unbox = TRUE
  )
  expect_error(
    read_zarr_array(zarr_group),
    "The provided path points to a Zarr group, but `read_zarr_array()` can only read arrays.",
    fixed = TRUE
  )
})

test_that("shortcut for single chunk arrays", {
  # https://github.com/Huber-group-EMBL/Rarr/pull/311
  single_chunk <- withr::local_tempfile(fileext = ".zarr")
  write_zarr_array(
    array(c(5L, 0L, 3L, 4L, 5L, 6L), dim = 6L),
    single_chunk,
    chunk_dim = 3L,
    data_type = "int32"
  )
  original <- Rarr:::.read_single_chunk
  local_mocked_bindings(
    .read_single_chunk = function(...) {
      message("single chunk shortcut")
      original(...)
    },
    .package = "Rarr"
  )
  # Requesting a full single chunk triggers the shortcut
  expect_message(
    read_zarr_array(single_chunk, index = list(1L:3L)),
    "single chunk shortcut"
  )
  # Requesting a subset of a single chunk triggers the shortcut
  expect_message(
    read_zarr_array(single_chunk, index = list(2L:3L)),
    "single chunk shortcut"
  )

  # The requested indices actually span two chunks
  # SHOULD NOT TRIGGER THE SHORTCUT
  expect_identical(
    read_zarr_array(single_chunk, index = list(3:4)),
    read_zarr_array(single_chunk)[3:4]
  ) |>
    expect_no_message()

  oversized_chunk <- withr::local_tempfile(fileext = ".zarr")
  write_zarr_array(
    array(1:6, dim = 6L),
    oversized_chunk,
    chunk_dim = 20L,
    data_type = "int32"
  ) |>
    expect_warning("larger than array dimensions")
  expect_message(
    read_zarr_array(oversized_chunk),
    "single chunk shortcut"
  )
})

test_that("shortcut for full chunk reads", {
  local_mocked_bindings(
    .extract_chunk = function(x, idx) {
      message("Subsetting chunk")
      rlang::inject(x[!!!idx, drop = FALSE])
    },
    .package = "Rarr"
  )
  p <- system.file(
    "extdata",
    "zarr_examples",
    "row-first",
    "int32.zarr",
    package = "Rarr"
  )
  read_zarr_array(p) |>
    # We should not call .extract_chunk() thus no messages
    expect_no_condition()
})
