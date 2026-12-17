test_that("scalar structured data types", {
  common_type_file <- system.file(
    "extdata",
    "zarr_examples",
    "structured",
    "common_type.zarr",
    package = "Rarr"
  )

  expect_silent(
    res <- read_zarr_array(common_type_file)
  )

  expect_shape(res, dim = c(10, 10))
})

test_that("unicode structured data types", {
  unicode_type_file <- system.file(
    "extdata",
    "zarr_examples",
    "structured",
    "unicode.zarr",
    package = "Rarr"
  )

  expect_silent(
    res <- read_zarr_array(unicode_type_file)
  )

  expect_shape(res, dim = c(10, 10))
})

test_that("inconsistent endian structured data types", {
  inconsistent_endian_file <- system.file(
    "extdata",
    "zarr_examples",
    "structured",
    "inconsistent_endian.zarr",
    package = "Rarr"
  )

  expect_no_condition(
    res <- read_zarr_array(inconsistent_endian_file)
  )

  expect_shape(res, dim = c(10, 10))
  expect_length(res[[1]], 6)
  expect_type(res[[1]], "list")
})

test_that("v3 structured data types", {
  v3_struct_file <- system.file(
    "extdata",
    "zarr_examples",
    "structured",
    "struct_v3.zarr",
    package = "Rarr"
  )

  expect_identical(
    .read_array_metadata(v3_struct_file)$fill_value,
    list(x = 0L, y = 0)
  )

  expect_silent(
    res <- read_zarr_array(v3_struct_file)
  )

  expect_shape(res, dim = c(10, 2))
  dim(res) <- NULL
  for (el in res) {
    expect_length(el, 2L)
    # FIXME: support names in structured datatypes
    # expect_named(el, c("x", "y"))
    expect_type(el[[1]], "integer")
    expect_type(el[[2]], "double")
  }

  v3_deprecated_structured_file <- system.file(
    "extdata",
    "zarr_examples",
    "structured",
    "structured_v3.zarr",
    package = "Rarr"
  )

  expect_silent(
    res <- read_zarr_array(v3_deprecated_structured_file)
  )

  expect_shape(res, dim = 100)
  dim(res) <- NULL
  for (el in res) {
    expect_length(el, 6L)
    expect_all_true(vapply(el, is.double, FUN.VALUE = logical(1)))
  }
})

test_that("nested structured data types are not supported", {
  nested_struct_file <- system.file(
    "extdata",
    "zarr_examples",
    "structured",
    "nested_structured_v3.zarr",
    package = "Rarr"
  )

  expect_error(
    read_zarr_array(nested_struct_file),
    "not supported"
  )
})
