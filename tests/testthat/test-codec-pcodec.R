test_that("numcodecs.pcodec can be read", {
  expect_equal(
    read_zarr_array(
      system.file(
        "extdata",
        "zarr_examples",
        "array-bytes-codecs",
        "pcodec",
        "uint16_numcodecs_pcodec.zarr",
        package = "Rarr"
      )
    ),
    array(
      c(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1),
      dim = 20L
    )
  )
})
