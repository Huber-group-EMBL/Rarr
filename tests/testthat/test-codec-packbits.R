test_that("read array with numcodecs packbits codec", {
  system.file(
    "extdata",
    "zarr_examples",
    "array-bytes-codecs",
    "packbits",
    "bool_packbits_v2.zarr",
    package = "Rarr"
  ) |>
    read_zarr_array() |>
    expect_identical(
      array(c(TRUE, FALSE, TRUE, FALSE, FALSE, FALSE, TRUE, FALSE, TRUE, FALSE))
    ) |>
    expect_no_warning() |>
    expect_no_error()

  system.file(
    "extdata",
    "zarr_examples",
    "array-bytes-codecs",
    "packbits",
    "bool_numcodecs_packbits.zarr",
    package = "Rarr"
  ) |>
    read_zarr_array() |>
    expect_identical(
      array(c(TRUE, FALSE, TRUE, FALSE, FALSE, FALSE, TRUE, FALSE, TRUE, FALSE))
    ) |>
    expect_no_warning() |>
    expect_no_error()
})

test_that("v3 packbits roundtrip", {
  p <- withr::local_tempfile(fileext = ".zarr")
  a <- array(
    c(TRUE, FALSE, TRUE, FALSE, FALSE, FALSE, TRUE, FALSE, TRUE, FALSE),
    dim = c(5, 2)
  )
  create_empty_zarr_array(
    p,
    dim = dim(a),
    chunk_dim = c(3, 1),
    data_type = "bool"
  )
  md <- Rarr:::.read_json_file(file.path(p, "zarr.json"))
  md$codecs <- c(
    list(
      list(name = "packbits")
    ),
    md$codecs[-1]
  )
  jsonlite::write_json(
    md,
    file.path(p, "zarr.json"),
    auto_unbox = TRUE,
    null = "null"
  )
  update_zarr_array(
    p,
    a,
    list(1:5, 1:2)
  )
  expect_identical(read_zarr_array(p), a)

  p <- withr::local_tempfile(fileext = ".zarr")
  a <- array(-5:5, dim = c(5, 2))
  create_empty_zarr_array(
    p,
    dim = dim(a),
    chunk_dim = c(3, 1),
    data_type = "int32"
  )
  md <- Rarr:::.read_json_file(file.path(p, "zarr.json"))
  md$codecs <- c(
    list(
      list(name = "packbits")
    ),
    md$codecs[-1]
  )
  jsonlite::write_json(
    md,
    file.path(p, "zarr.json"),
    auto_unbox = TRUE,
    null = "null"
  )
  update_zarr_array(
    p,
    a,
    list(1:5, 1:2)
  )
  expect_identical(read_zarr_array(p), a)

  p <- withr::local_tempfile(fileext = ".zarr")
  a <- array(1:10, dim = c(5, 2))
  create_empty_zarr_array(
    p,
    dim = dim(a),
    chunk_dim = c(3, 1),
    data_type = "uint16"
  )
  md <- Rarr:::.read_json_file(file.path(p, "zarr.json"))
  md$codecs <- c(
    list(
      list(name = "packbits")
    ),
    md$codecs[-1]
  )
  jsonlite::write_json(
    md,
    file.path(p, "zarr.json"),
    auto_unbox = TRUE,
    null = "null"
  )
  update_zarr_array(
    p,
    a,
    list(1:5, 1:2)
  )
  expect_identical(read_zarr_array(p), a)

  p <- withr::local_tempfile(fileext = ".zarr")
  a <- array(as.numeric(1:10), dim = c(5, 2))
  create_empty_zarr_array(
    p,
    dim = dim(a),
    chunk_dim = c(3, 1),
    data_type = "float64"
  )
  md <- Rarr:::.read_json_file(file.path(p, "zarr.json"))
  md$codecs <- c(
    list(
      list(name = "packbits")
    ),
    md$codecs[-1]
  )
  jsonlite::write_json(
    md,
    file.path(p, "zarr.json"),
    auto_unbox = TRUE,
    null = "null"
  )
  update_zarr_array(
    p,
    a,
    list(1:5, 1:2)
  )
  expect_identical(read_zarr_array(p), a)
})
