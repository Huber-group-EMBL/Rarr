test_that("Inf fill-values are understood correctly", {
  zarr <- system.file(
    "extdata",
    "zarr_examples",
    "fill-values",
    "double-inf.zarr",
    package = "Rarr"
  )

  fill_val <- Inf
  expect_silent(data <- read_zarr_array(zarr, index = list(1:2, 1:10)))

  # The first row should all be 1
  expect_identical(data[1, ], rep(1, 10))

  # Second row is Inf
  expect_equal(data[2, ], rep(fill_val, 10))

  # Read a chunk that isn't on disk, only generated from fill value
  expect_silent(data2 <- read_zarr_array(zarr, index = list(19:20, 1:10)))
  expect_equal(as.vector(data2), rep(fill_val, length(data2)))

  expect_identical(
    expect_no_condition(
      read_zarr_array(system.file(
        "extdata",
        "zarr_examples",
        "fill-values",
        "double-inf_v3.zarr",
        package = "Rarr"
      ))
    ),
    read_zarr_array(system.file(
      "extdata",
      "zarr_examples",
      "fill-values",
      "double-inf.zarr",
      package = "Rarr"
    ))
  )
})

test_that("-Inf fill-values are understood correctly", {
  zarr <- system.file(
    "extdata",
    "zarr_examples",
    "fill-values",
    "double-neginf.zarr",
    package = "Rarr"
  )

  fill_val <- -Inf
  expect_silent(data <- read_zarr_array(zarr, index = list(1:2, 1:10)))

  # The first row should all be 1
  expect_identical(data[1, ], rep(1, 10))

  # Second row is -Inf
  expect_equal(data[2, ], rep(fill_val, 10))

  # Read a chunk that isn't on disk, only generated from fill value
  expect_silent(data2 <- read_zarr_array(zarr, index = list(19:20, 1:10)))
  expect_equal(as.vector(data2), rep(fill_val, length(data2)))

  expect_identical(
    expect_no_condition(
      read_zarr_array(system.file(
        "extdata",
        "zarr_examples",
        "fill-values",
        "double-neginf_v3.zarr",
        package = "Rarr"
      ))
    ),
    read_zarr_array(system.file(
      "extdata",
      "zarr_examples",
      "fill-values",
      "double-neginf.zarr",
      package = "Rarr"
    ))
  )
})

test_that("NA fill-values are understood correctly", {
  for (data_type in c("integer", "double")) {
    zarr_na_fill <- withr::local_tempfile(fileext = ".zarr/")

    create_empty_zarr_array(
      zarr_na_fill,
      dim = c(4, 10),
      chunk_dim = c(2, 5),
      data_type = data_type,
      fill_value = as(NA, data_type)
    )

    metadata <- .read_array_metadata(zarr_na_fill)
    expect_identical(metadata$fill_value, as(NA, data_type))

    index <- list(2:3, 2:6)
    res <- read_zarr_array(zarr_na_fill, index = index)

    expect_true(
      all(is.na(res))
    )
    expect_type(res, data_type)

    m <- matrix(as(10, data_type), nrow = 2, ncol = 5)
    update_zarr_array(zarr_na_fill, m, index)
    res <- read_zarr_array(zarr_na_fill)
    expect_type(res, data_type)
    expect_identical(res[1, 1], as(NA, data_type))
    expect_identical(res[2:3, 2:6], m)
  }
})

test_that("non-NA values represented as bytes work", {
  zarr <- system.file(
    "extdata",
    "zarr_examples",
    "fill-values",
    "bytes_representation.zarr",
    package = "Rarr"
  )

  expect_silent(data <- read_zarr_array(zarr, index = list(1:2, 1:10)))
  expect_true(all(data == 222))
})

test_that("fill-values on empty slices", {
  # https://github.com/Huber-group-EMBL/Rarr/issues/137
  m <- matrix(runif(30), c(5, 6))
  my_zarr3 <- withr::local_tempfile(fileext = ".zarr")
  write_zarr_array(m, zarr_array_path = my_zarr3, chunk_dim = c(2, 3))

  expect_type(
    read_zarr_array(my_zarr3, list(1:2, integer(0))),
    "double"
  )
})
