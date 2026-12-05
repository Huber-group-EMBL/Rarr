test_that("check_index errors for mismatched dimensions", {
  expect_error(
    check_index(index = list(1), metadata = list(shape = c(10, 10)))
  )
})


test_that("check_index errors for negative indices", {
  expect_error(
    check_index(index = list(-1, 1), metadata = list(shape = c(10, 10)))
  )
})


test_that("check_index errors for indices outside extent", {
  expect_error(
    check_index(index = list(100, 1), metadata = list(shape = c(10, 10)))
  )
})

test_that("check_index errors for non-integer indices", {
  expect_error(
    check_index(index = list(1.5, 1), metadata = list(shape = c(10, 10)))
  )
})

test_that("integer(0) indexing works correctly", {
  zarr_v2 <- system.file(
    package = "Rarr",
    "extdata",
    "zarr_examples",
    "column-first",
    "int32.zarr"
  )
  expect_no_condition(
    res <- read_zarr_array(zarr_v2, list(integer(0), integer(0), integer(0)))
  )
  expect_shape(res, dim = c(0, 0, 0))

  zarr_v3 <- system.file(
    package = "Rarr",
    "extdata",
    "zarr_examples",
    "column-first",
    "int32_v3.zarr"
  )
  expect_no_condition(
    res <- read_zarr_array(zarr_v3, list(integer(0), integer(0), integer(0)))
  )
  expect_shape(res, dim = c(0, 0, 0))

  # Edge case from https://github.com/Huber-group-EMBL/Rarr/issues/112#issuecomment-3842837618.
  # This happens because the scalar case is special-cased.
  zarr_scalar_v3 <- system.file(
    package = "Rarr",
    "extdata",
    "zarr_examples",
    "scalar",
    "scalar_v3.zarr"
  )
  expect_no_condition(
    res <- read_zarr_array(zarr_scalar_v3, list(integer(0)))
  )
  expect_identical(res, integer(0), ignore_attr = "dim")
})

test_that("out of order indices are handled correctly", {
  # Used in ZarrArray for example.
  # See https://github.com/Huber-group-EMBL/Rarr/issues/211
  zarr_v2 <- system.file(
    package = "Rarr",
    "extdata",
    "zarr_examples",
    "column-first",
    "int32.zarr"
  )
  # Non-compact indices
  expect_no_condition(
    res1 <- read_zarr_array(zarr_v2, list(c(3, 1), c(2, 1), c(1, 3)))
  )
  expect_shape(res1, dim = c(2, 2, 2))
  expect_no_condition(
    res2 <- read_zarr_array(zarr_v2, list(c(1, 3), c(1, 2), c(3, 1)))
  )
  expect_identical(
    res1,
    res2[c(2, 1), c(2, 1), c(2, 1)]
  )

  # Compact index ranges
  expect_no_condition(
    res3 <- read_zarr_array(zarr_v2, list(3:1, 2:1, 1:3))
  )
  expect_shape(res3, dim = c(3, 2, 3))
  expect_no_condition(
    res4 <- read_zarr_array(zarr_v2, list(1:3, 1:2, 3:1))
  )
  expect_identical(
    res3,
    res4[c(3, 2, 1), c(2, 1), c(3, 2, 1)]
  )

  # Full read but out of order. Relevant to test shortcut when not subsetting
  # the chunk.
  # https://github.com/Huber-group-EMBL/Rarr/issues/241
  res5 <- read_zarr_array(zarr_v2, list(30:1, 20:1, 10:1))
  expect_identical(
    res5,
    read_zarr_array(zarr_v2)[c(30:1), c(20:1), c(10:1)]
  )
})

test_that("large chunk indices are handled correctly", {
  # A bug used to write large chunk indices with scientific notation (c/1e+05 instead of c/100001)
  # https://github.com/Huber-group-EMBL/Rarr/pull/309
  many_chunks <- withr::local_tempfile(fileext = ".zarr")
  create_empty_zarr_array(
    many_chunks,
    dim = 200000L,
    chunk_dim = 1L,
    data_type = "int32",
    fill_value = 0L,
    zarr_version = 3L,
    compressor = NULL
  )
  update_zarr_array(
    many_chunks,
    x = array(7L),
    index = list(as.numeric(100001))
  )
  expect_identical(
    list.files(many_chunks, recursive = TRUE),
    c("c/100000", "zarr.json")
  )
  expect_identical(
    read_zarr_array(many_chunks, index = list(as.numeric(100001))),
    array(7L)
  )
  expect_identical(
    read_zarr_array(many_chunks, index = list(100001L)),
    array(7L)
  )
})


test_that("consecutive runs that don't start at 1 are written and read", {
  # the expected array is built in base R, independently of the chunk mapping
  check_run <- function(index, dim, chunk_dim, info) {
    path <- withr::local_tempfile(fileext = ".zarr")
    create_empty_zarr_array(
      path,
      dim = dim,
      chunk_dim = chunk_dim,
      data_type = "integer",
      fill_value = 0L,
      zarr_version = 3
    )
    x <- array(seq_len(prod(lengths(index))), dim = lengths(index))
    update_zarr_array(path, x = x, index = index)

    expected <- array(0L, dim = dim)
    expected <- do.call(`[<-`, c(list(expected), index, list(value = x)))
    expect_identical(read_zarr_array(path), expected, info = info)
    expect_identical(read_zarr_array(path, index = index), x, info = info)
  }

  runs <- list(
    unaligned = 6:11,
    within_one_chunk = 6:7,
    spanning_chunks = 3:22,
    final_partial_chunk = 17:23,
    single = 10L,
    decreasing = 7:5,
    decreasing_from_1 = 3:1,
    materialised = c(6L, 7L, 8L, 9L)
  )
  for (name in names(runs)) {
    check_run(list(runs[[name]]), 23, 2, name)
    check_run(list(runs[[name]]), 23, 4, name)
  }
  check_run(list(3:9, 4:6), c(10, 8), c(4, 3), "2D")
  check_run(list(3:9, c(2L, 7L, 5L)), c(10, 8), c(4, 3), "2D, mixed")
})

test_that("is.consecutive() accepts only increasing runs of consecutive values", {
  expect_true(is.consecutive(5:9))
  expect_true(is.consecutive(c(5L, 6L, 7L)))
  expect_true(is.consecutive(3))
  expect_false(is.consecutive(sort(c(1L, 3L:10L))))
  expect_false(is.consecutive(9:5))
  expect_false(is.consecutive(c(5L, 5L, 7L)))
  expect_false(is.consecutive(c(5L, 7L, 6L)))
  expect_false(is.consecutive(c(5L, NA, 7L)))
  expect_false(is.consecutive(integer(0)))
})

full_chunk_flags <- function(index, chunk_dim) {
  metadata <- list(shape = lengths(index) + 100L)
  res <- Rarr:::.chunk_positions_by_chunk(index, metadata, chunk_dim)
  vapply(
    sort(names(res)),
    \(nm) res[[nm]]$full_chunk,
    logical(1L)
  )
}

test_that("full_chunk has one flag per chunk for consecutive indices", {
  # Starting at 1, aligned and cropped
  expect_identical(unname(full_chunk_flags(list(1:4), 4L)), TRUE)
  expect_identical(unname(full_chunk_flags(list(1:6), 4L)), c(TRUE, FALSE))
  # Not starting at 1, aligned on the chunk end
  expect_identical(unname(full_chunk_flags(list(3:8), 4L)), c(FALSE, TRUE))
  expect_identical(unname(full_chunk_flags(list(2:3), 4L)), FALSE)
  expect_identical(unname(full_chunk_flags(list(5:12), 4L)), c(TRUE, TRUE))
  expect_identical(
    unname(full_chunk_flags(list(3:10), 4L)),
    c(FALSE, TRUE, FALSE)
  )
})

test_that("full_chunk combines dimensions (full only if full in all)", {
  # dim 1: chunks 0 (full) and 1 (cropped); dim 2: chunks 0 (full), 1 (full), 2 (cropped)
  flags <- full_chunk_flags(list(1:6, 1:13), c(4L, 5L))
  expect_length(flags, 6L)
  expect_identical(
    flags[c("c/0/0", "c/0/1", "c/0/2", "c/1/0", "c/1/1", "c/1/2")],
    c(
      "c/0/0" = TRUE,
      "c/0/1" = TRUE,
      "c/0/2" = FALSE,
      "c/1/0" = FALSE,
      "c/1/1" = FALSE,
      "c/1/2" = FALSE
    )
  )
})

test_that("chunks at the border are written full size in several dimensions", {
  zarr_path <- withr::local_tempfile(fileext = ".zarr")
  x <- array(1:56, dim = c(8, 7))
  write_zarr_array(
    x,
    zarr_path,
    chunk_dim = c(4, 5),
    compressor = NULL,
    data_type = "int32",
    zarr_version = 2L
  )
  # Every chunk, including the ones cropped in one or both dimensions,
  # is stored with the full 4 x 5 x 4 bytes
  chunk_files <- list.files(zarr_path, pattern = "^[0-9]+\\.[0-9]+$")
  expect_length(chunk_files, 4L)
  expect_true(all(file.info(file.path(zarr_path, chunk_files))$size == 80))
  expect_identical(read_zarr_array(zarr_path), x)
})
