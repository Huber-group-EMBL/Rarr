#' Print a summary of a Zarr array or group
#'
#' When reading a Zarr array using [read_zarr_array()] it is necessary to know
#' its shape and size. `zarr_overview()` can be used to get a quick overview of
#' the array shape and contents, based on the `.zarray` (Zarr v2) or `zarr.json`
#' (Zarr v3) metadata file each array contains.
#'
#' The function currently prints the following information to the R console:
#'  - array path
#'  - array shape and size
#'  - chunk and size
#'  - the number of chunks
#'  - the datatype of the array
#'  - codec used for data compression (if any)
#'
#' If given the path to a group of arrays the function will attempt to print the
#' details of all sub-arrays in the group.
#'
#' @param zarr_array_path A character vector of length 1.  This provides the
#'   path to a Zarr array or group of arrays. This can either be on a local file
#'   system or on S3 storage. When `store` is provided, this is the path of the
#'   node relative to the store root, e.g. `"arr"` or `"group"`.
#' @param s3_client A list representing an S3 client.  This should be produced
#' by [paws.storage::s3()].
#' @param store An `IcechunkStore` or an `IcechunkSession` from the
#'   [icechunk](https://github.com/earth-mover/icechunk) package, or `NULL`
#'   (the default). When provided, the metadata is read from the store.
#' @param as_data_frame Logical determining whether the Zarr array details
#'   should be printed to screen (`FALSE`) or returned as a `data.frame`
#'   (`TRUE`) so they can be used computationally.
#'
#' @return If `as_data_frame = FALSE` the function invisible returns `TRUE` if
#'   successful.  However it is primarily called for the side effect of printing
#'   details of the Zarr array(s) to the screen.  If `as_data_frame = TRUE` then
#'   a `data.frame` containing details of the array is returned.
#'
#' @examples
#'
#' ## Using a local file provided with the package
#' z1 <- system.file("extdata", "zarr_examples", "row-first",
#'   "int32.zarr",
#'   package = "Rarr"
#' )
#'
#' ## read the entire array
#' zarr_overview(zarr_array_path = z1)
#'
#' ## using a file on S3 storage
#' \donttest{
#' z2 <- "https://noaa-nwm-retro-v2-zarr-pds.s3.amazonaws.com/feature_id/"
#' zarr_overview(z2)
#' }
#' @export
zarr_overview <- function(
  zarr_array_path,
  s3_client = NULL,
  store = NULL,
  as_data_frame = FALSE
) {
  args <- .prepare_store_or_path(zarr_array_path, s3_client, store)
  zarr_array_path <- args$path
  s3_client <- args$s3_client
  store <- args$store

  exists_metadata <- .store_check_exist(
    zarr_array_path,
    files = c(METADATA_V2_FILES, METADATA_V3_FILES),
    s3_client = s3_client,
    store = store
  )
  if (exists_metadata[".zarray"]) {
    type <- "array"
  } else if (any(exists_metadata[c(".zgroup", ".zmetadata")])) {
    type <- "group"
  } else if (exists_metadata["zarr.json"]) {
    type <- .read_json_file(
      paste0(zarr_array_path, "zarr.json"),
      s3_client = s3_client,
      store = store
    )$node_type
  } else {
    stop(
      "The path does not contain any metadata files.",
      call. = FALSE
    )
  }

  if (type == "group") {
    dot_zmeta <- read_zarr_consolidated_metadata(
      zarr_path = zarr_array_path,
      s3_client = s3_client,
      store = store
    )
    group_attrs <- read_zarr_attributes(
      zarr_path = zarr_array_path,
      s3_client = s3_client,
      store = store
    )
    is_array <- vapply(
      dot_zmeta,
      function(x) x$node_type == "array",
      FUN.VALUE = logical(1L)
    )
    arrays <- names(dot_zmeta)[is_array]
    tmp <- lapply(
      arrays,
      FUN = function(x) {
        .rbind_array_metadata(
          array_name = x,
          metadata = dot_zmeta,
          zarr_array_path = zarr_array_path,
          has_attrs = length(dot_zmeta[[x]]$attributes) > 0L
        )
      }
    )
    res <- do.call(rbind.data.frame, tmp)
    if (as_data_frame) {
      return(res)
    }
    cat("Type: Group of Arrays\n")
    cat(
      "Path: ",
      normalizePath(zarr_array_path, mustWork = FALSE),
      "\n",
      sep = ""
    )
    cat(
      "Attributes: ",
      if (length(group_attrs) > 0L) "yes" else "no",
      "\n",
      sep = ""
    )
    if (NROW(res) > 0L) {
      cat("Arrays:\n---\n")
      .print_array_metadata(res, indent = "  ")
    }
    invisible(TRUE)
  } else {
    array_metadata <- .read_array_metadata(
      zarr_path = zarr_array_path,
      s3_client = s3_client,
      store = store
    )
    array_attrs <- read_zarr_attributes(
      zarr_path = zarr_array_path,
      s3_client = s3_client,
      store = store
    )
    res <- .rbind_array_metadata(
      array_name = basename(zarr_array_path),
      metadata = array_metadata,
      # sub() rather than dirname(), which returns "." for top-level node paths
      zarr_array_path = sub("[^/]+/?$", "", zarr_array_path),
      has_attrs = length(array_attrs) > 0L
    )
    if (as_data_frame) {
      return(res)
    }
    cat("Type: Array\n")
    .print_array_metadata(res)
    invisible(TRUE)
  }
}

.rbind_array_metadata <- function(
  array_name,
  metadata,
  zarr_array_path,
  has_attrs
) {
  if (array_name %in% names(metadata)) {
    array_metadata <- metadata[[array_name]]
  } else {
    array_metadata <- metadata
  }
  # FIXME: This is redundant with .read_array_metadata() but we didn't go
  # through it if we are dealing with consolidated metadata.
  names(array_metadata$codecs) <- vapply(
    array_metadata$codecs,
    function(x) x$name,
    character(1L)
  )

  chunk_shape <- unlist(array_metadata$chunk_grid$configuration$chunk_shape)
  data_shape <- unlist(array_metadata$shape)
  nchunks <- ceiling(
    data_shape / chunk_shape
  )

  codecs <- array_metadata$codecs
  compressor <- names(codecs)[match(
    TRUE,
    names(codecs) %in% CODEC_BYTES_BYTES
  )]
  endianness <- codecs[["bytes"]][["configuration"]][["endian"]]

  res <- data.frame(
    path = paste0(zarr_array_path, array_name),
    zarr_format = array_metadata$zarr_format,
    data_type = if (is.list(array_metadata$data_type)) {
      array_metadata$data_type$name
    } else {
      array_metadata$data_type
    },
    # We already introduce default values in .convert_metadata_version() but
    # these do not exist when reading v3 metadata directly.
    endianness = endianness %||% NA_character_,
    compressor = compressor %||% NA_character_
  )
  res$dim <- list(data_shape)
  res$chunk_dim <- list(chunk_shape)
  res$nchunks <- list(nchunks)
  res$attributes <- has_attrs
  return(res)
}

.print_array_metadata <- function(array_metadata_df, indent = "") {
  fields <- c(
    "Path",
    "Zarr Format",
    "Shape",
    "Chunk Shape",
    "No. of Chunks",
    "Data Type",
    "Endianness",
    "Compressor",
    "Attributes"
  )
  compressor <- array_metadata_df$compressor
  compressor[is.na(compressor)] <- "None"
  fields <- paste0(indent, fields, ": %s")
  formatted <- sprintf(
    paste(fields, collapse = "\n"),
    array_metadata_df$path,
    array_metadata_df$zarr_format,
    vapply(
      array_metadata_df$dim,
      function(x) {
        paste(unlist(x), collapse = " x ")
      },
      character(1L)
    ),
    vapply(
      array_metadata_df$chunk_dim,
      function(x) {
        paste(unlist(x), collapse = " x ")
      },
      character(1L)
    ),
    vapply(
      array_metadata_df$nchunks,
      function(x) {
        chunks <- unlist(x)
        paste0(prod(chunks), " (", paste(chunks, collapse = " x "), ")")
      },
      character(1L)
    ),
    array_metadata_df$data_type,
    array_metadata_df$endianness,
    compressor,
    # Equivalent but ~5x faster than ifelse(attributes, "yes", "no")
    c("yes", "no")[2L - array_metadata_df$attributes]
  )
  cat(formatted, sep = "\n---\n")
}

#' Read the `.zarray` or `zarr.json` metadata file associated with a Zarr array
#'
#' @param zarr_path A character vector of length 1.  This provides the
#'   path to a Zarr array or group of arrays. This can either be on a local file
#'   system or on S3 storage.
#' @param s3_client A list representing an S3 client.  This should be produced
#' by [paws.storage::s3()].
#' @param store An `IcechunkStore` or an `IcechunkSession` from the
#'   [icechunk](https://github.com/earth-mover/icechunk) package, or `NULL`
#'   (the default). When provided, the metadata is read from the store.
#'
#' @returns A list containing the array metadata
#'
#' @importFrom grumpy parse_npy_datatype
#'
#' @keywords internal
.read_array_metadata <- function(zarr_path, s3_client = NULL, store = NULL) {
  if (is.null(store)) {
    zarr_path <- .normalize_array_path(zarr_path)
  }
  metadata_file <- c(".zarray", "zarr.json") |>
    .store_check_exist(
      zarr_path,
      files = _,
      s3_client = s3_client,
      store = store
    )

  if (metadata_file[".zarray"] && metadata_file["zarr.json"]) {
    stop(
      "The path contains both `.zarray` (Zarr V2 specification) and ",
      "`zarr.json` (Zarr V3 specification) metadata files.\n",
      "An array or group must conform to either the Zarr V2 or V3 ",
      "specification.",
      call. = FALSE
    )
  }
  if (!any(metadata_file)) {
    stop(
      "The path does not contain any metadata files. ",
      "It must contain one of:\n",
      "  - `.zarray` (Zarr V2 specification)\n",
      "  - `zarr.json` (Zarr V3 specification)",
      call. = FALSE
    )
  }

  metadata_path <- paste0(zarr_path, names(metadata_file)[metadata_file])

  metadata <- .read_json_file(metadata_path, s3_client, store = store)

  if (metadata$zarr_format == 2L) {
    ## if we do this here, we save many repeated calls to .parse_npy_datatype
    ## the parsed version is used each time a chunk is read
    metadata$datatype <- parse_npy_datatype(metadata$dtype)
    metadata <- .convert_metadata_version(
      metadata,
      version_from = 2L,
      version_to = 3L
    )
  } else if (metadata$node_type == "group") {
    return(metadata)
  } else {
    metadata <- .normalize_v3_metadata(metadata)
  }

  if (length(metadata$shape) == 0L) {
    # Empty tuple in shape means we are dealing with a scalar.
    metadata$shape <- 1L
    metadata$chunk_grid <- list(
      name = "regular",
      configuration = list(chunk_shape = 1L)
    )
  }

  metadata$fill_value <- .update_fill_value(
    metadata$fill_value,
    metadata$datatype,
    metadata$data_type
  )

  return(metadata)
}

#' Apply Zarr v3-specific fixups to raw array metadata
#'
#' Called after reading a `zarr.json` file for an array node.  Performs four
#' normalisation steps that are needed before the metadata can be used by the
#' rest of the package:
#'
#' 1. Parse the `data_type` string into an R-friendly `datatype` list.
#' 2. Name `codecs` by their `name` field for O(1) lookup.
#' 3. Replicate the `endian` field across all fields of struct datatypes so
#'    that downstream chunk-reading code can treat it uniformly.
#'
#' @param metadata A list as returned by [.read_json_file()] for a Zarr v3
#'   array node (i.e. `metadata$zarr_format == 3L` and
#'   `metadata$node_type == "array"`).
#'
#' @returns The modified `metadata` list.
#'
#' @keywords internal
#' @noRd
.normalize_v3_metadata <- function(metadata) {
  metadata$datatype <- .parse_datatype_v3(metadata$data_type)

  # We shouldn't have any case where x$name is NULL since the v3 spec states
  # 'name' MUST be a plain string.
  names(metadata$codecs) <- vapply(
    metadata$codecs,
    function(x) x$name,
    character(1L)
  )

  # Legacy bytes-bytes codec. Now an array-bytes codec in v3.
  if (!is.null(metadata$codecs[["numcodecs.packbits"]])) {
    array_bytes_codec <- which(names(metadata$codecs) %in% CODEC_ARRAY_BYTES)
    metadata$codecs[[array_bytes_codec]] <- list(
      name = "packbits",
      configuration = list(
        padding_encoding = "first_byte"
      )
    )
    names(metadata$codecs)[array_bytes_codec] <- "packbits"
    metadata$codecs[["numcodecs.packbits"]] <- NULL
  }
  # Set endian to NA for 1-byte types; replicate across struct fields
  if (!is.null(metadata$codecs[["bytes"]])) {
    endian <- metadata$codecs[["bytes"]]$configuration$endian %||%
      NA_character_
    # In v3 struct datatypes, endian is defined only once for the whole array
    # but our reading infra (based on v2) expects it per base type.
    endian <- rep(endian, length(metadata$datatype$base_type))
    metadata$codecs[["bytes"]]$configuration$endian <- endian
    metadata$datatype$endian <- endian
  }

  return(metadata)
}

#' Convert special fill values from strings to numbers
#'
#' The raw fill value as returned by .read_json_file() often won't have the
#' "correct" type, that is, the R type that aligns with 'datatype$base_type'.
#' This happens for example when it's a string that encodes special double
#' values like NaN, Inf, or -Inf. If the string is not turned into a double
#' then R will create arrays of type character instead of double if the chunk
#' isn't present on disk. It also happens if the raw fill value is the "NA"
#' string and 'datatype$base_type' is "int", "uint", "float", or "bfloat".
#' This function updates the fill value to be R's representation of these
#' special values. In particular, it makes sure that the updated fill value
#' has the R type that aligns with 'datatype$base_type'.
#' A "null" fill value implies no missing values. We set this to NA as you
#' can't create an array of type NULL in R. It should have no impact if there
#' are really no missing values.
#'
#' @param fill_value The fill value as read from the Zarr metadata.
#' @param datatype A list of details for the array datatype.  Expected to be
#' produced by [grumpy::parse_npy_datatype()].
#'
#' @return Returns a modified fill value with the "correct" type.
#'
#' @keywords internal
#' @noRd
.update_fill_value <- function(fill_value, datatype, data_type) {
  if (length(datatype$base_type) > 1L) {
    if (data_type$name == "struct") {
      return(mapply(
        function(fill, bt, endian, nbytes, dt_v3) {
          .update_fill_value(
            fill,
            list(base_type = bt, endian = endian, nbytes = nbytes),
            data_type = dt_v3$data_type
          )
        },
        fill_value,
        datatype$base_type,
        datatype$endian,
        datatype$nbytes,
        data_type$configuration$fields,
        SIMPLIFY = FALSE
      ))
    }
    if (data_type$name == "structured") {
      decoded_fill_value <- jsonlite::base64_dec(fill_value)
      fill_value <- vector("list", length(datatype$base_type))
      for (i in seq_along(datatype$base_type)) {
        el_fill_value <- decoded_fill_value[seq_len(datatype$nbytes[i])]
        fill_value[[i]] <- convert_bytes_to_array(
          el_fill_value,
          datatype$base_type[i],
          shape = NULL,
          datatype$nbytes[i],
          "little"
        )
        decoded_fill_value <- decoded_fill_value[-seq_len(datatype$nbytes[i])]
      }
      return(fill_value)
    }
  }
  ## a null fill value implies no missing values (v2 only).
  ## We set to NA as you can't create an array of NULL in R
  fill_value <- fill_value %||% NA
  wanted_type <- .mode_from_datatype(data_type)
  if (
    wanted_type == "double" &&
      is.character(fill_value) &&
      startsWith(fill_value, "0x")
  ) {
    hex_clean <- sub("^0x", "", fill_value)
    byte_pairs <- paste0(
      "0x",
      regmatches(hex_clean, gregexpr(".{2}", hex_clean))[[1L]]
    )
    # Swap endianness
    endian <- switch(
      datatype$endian,
      "little" = "big",
      "big" = "little"
    )
    return(readBin(
      as.raw(byte_pairs),
      what = wanted_type,
      size = datatype$nbytes,
      endian = endian
    ))
  }
  ## This coercion can emit a warning in various circumstances e.g.
  ## when coercing "NA" to "integer" or ""double", or when 'fill_value'
  ## is junk or meaningless. The latter happens for example for various
  ## datasets in extdata/zarr_examples/structured/ (e.g. common_type.zarr,
  ## inconsistent_endian.zarr, structured_v3.zarr) where 'fill_value' is
  ## set to "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA".
  ## Note that 'storage.mode(fill_value) <- "double"' does the right thing
  ## when 'fill_value' is "NaN", "Infinity", or "-Infinity" so doesn't
  ## need special casing.
  suppressWarnings(storage.mode(fill_value) <- wanted_type) # nolint: implicit_assignment_linter.
  return(fill_value)
}

#' Read consolidated metadata
#'
#' @inheritParams .read_array_metadata
#' @param consolidate One of `"never"` (default), `"missing"` or `"always"`.
#'   This controls whether the consolidated metadata needs to be (re)generated
#'   on the fly, in memory. If `"never"` then the consolidated metadata is only
#'   read if it already exists, and `NULL` is returned otherwise. If `"missing"`
#'   then the consolidated metadata is generated if it does not already exist.
#'   If `"always"` then the consolidated metadata is always (re)generated, even
#'   if it already exists.
#'
#' @returns A list containing the consolidated metadata, formatted as Zarr v3
#'   consolidated metadata.
#'   If `consolidate = "never"` and the consolidated metadata does not exist,
#'   `NULL` is returned.
#'
#' @details
#' This is stored in the `.zmetadata` (Zarr v2) or `zarr.json` (Zarr v3) file at
#' the root of a Zarr store.
#'
#' Note that it is not documented in the official Zarr specification, because
#' it is not (yet?) part of the standard.
#'
#' In particular, it lists the location of all the metadata files for arrays in
#' the current group, so it is not necessary to crawl to discover them. It
#' leads to much better performance, in particular when reading arrays from S3
#' storage.
#'
#' @references
#' <https://zarr.readthedocs.io/en/latest/user-guide/consolidated_metadata.html>
#'
#' @importFrom grumpy parse_npy_datatype
#'
#' @export
#'
#' @examples
#' z <- system.file("extdata", "zarr_examples", "metadata", "consolidated.zarr", package = "Rarr")
#' m <- read_zarr_consolidated_metadata(z)
#' head(m)
#'
read_zarr_consolidated_metadata <- function(
  zarr_path,
  consolidate = c("never", "missing", "always"),
  s3_client = NULL,
  store = NULL
) {
  consolidate <- match.arg(consolidate)
  args <- .prepare_store_or_path(zarr_path, s3_client, store)
  zarr_path <- args$path
  s3_client <- args$s3_client
  store <- args$store

  if (!is.null(store)) {
    ## Regenerating consolidated metadata requires listing and possibly
    ## writing to the store, which is not supported yet.
    if (consolidate != "never") {
      stop(
        "Regenerating the consolidated metadata (consolidate = '",
        consolidate,
        "') is not supported when reading from a store. ",
        "Use consolidate = 'never' instead.",
        call. = FALSE
      )
    }
    zmeta_path <- paste0(zarr_path, "zarr.json")
    if (!.store_check_exist(zarr_path, "zarr.json", store = store)) {
      return(NULL)
    }
    zmeta <- .read_json_file(zmeta_path, store = store)
  } else if (consolidate == "always") {
    zmeta <- zarr_consolidate_metadata(
      zarr_path,
      s3_client = s3_client,
      action = "return"
    )
  } else {
    metadata_file <- .store_check_exist(
      zarr_path,
      files = c(".zmetadata", "zarr.json"),
      s3_client
    )
    if (metadata_file[".zmetadata"] && metadata_file["zarr.json"]) {
      stop(
        "The path contains both `.zmetadata` (Zarr V2 specification) and ",
        "`zarr.json` (Zarr V3 specification) consolidated metadata files.\n",
        "An array or group must conform to either the Zarr V2 or V3 ",
        "specification.",
        call. = FALSE
      )
    }

    if (!metadata_file[".zmetadata"] && !metadata_file["zarr.json"]) {
      if (consolidate == "never") {
        return(NULL)
      }
      # No need to check consolidate == "missing" as we've used other values
      # already
      zmeta <- zarr_consolidate_metadata(
        zarr_path,
        s3_client = s3_client,
        action = "return"
      )
    } else {
      zmeta_path <- paste0(zarr_path, names(metadata_file)[metadata_file])

      # At this stage, we are sure the file exists
      zmeta <- .read_json_file(zmeta_path, s3_client)
    }
  }
  if (isTRUE(zmeta$zarr_format == 3L)) {
    # zarr_format might not exist. E.g, in v2 so isTRUE().
    if (zmeta$node_type == "array") {
      return(NULL)
    }
    zmeta <- zmeta$consolidated_metadata$metadata
  } else {
    zmeta <- .convert_consolidated_metadata_version(
      zmeta$metadata,
      2L,
      3L
    )
  }

  if (length(zmeta) == 0L) {
    warning(
      "The consolidated metadata file was found but was empty. ",
      "Consider filling it with `zarr_consolidate_metadata()`.",
      call. = FALSE
    )
  }
  return(zmeta)
}

#' Read the attributes associated with a Zarr array or group
#'
#' @inheritParams .read_array_metadata
#' @param missing A character vector of length 1. This determines the behaviour
#'   when no file containing attributes is found. This can be one of:
#'  - "ignore" (the default): `NULL` is returned silently
#'  - "warning": a warning is issued and `NULL` is returned.
#'  - "error": an error is raised.
#'
#' @returns A list containing the attributes. If the file containing attributes
#' (`.zattrs` for Zarr v2 or `zarr.json` for Zarr v3) exists but no attributes
#' are provided, `NULL` is returned.
#'
#' @examples
#' read_zarr_attributes(
#'   "https://livingobjects.ebi.ac.uk/bioimaging-integrator-data/S-BIAD800/f49ada41-43bf-47ff-99b9-bdf8cc311ce3/f49ada41-43bf-47ff-99b9-bdf8cc311ce3.zarr/0/"
#' )
#'
#' @export
read_zarr_attributes <- function(
  zarr_path,
  s3_client = NULL,
  store = NULL,
  missing = c("ignore", "warning", "error")
) {
  missing <- match.arg(missing)
  args <- .prepare_store_or_path(zarr_path, s3_client, store)
  zarr_path <- args$path
  s3_client <- args$s3_client
  store <- args$store

  exists_attribute_files <- .store_check_exist(
    zarr_path,
    c(".zattrs", "zarr.json"),
    s3_client,
    store
  )

  if (!any(exists_attribute_files)) {
    msg <- paste(
      "No file that could contain attributes",
      "(either `.zattrs` for v2 or `zarr.json` for v3)",
      "was found in the path."
    )
    if (missing == "error") {
      stop(msg, call. = FALSE)
    }
    if (missing == "warning") {
      warning(msg, call. = FALSE)
    }
    return(NULL)
  }
  if (all(exists_attribute_files)) {
    stop(
      "The path contains both `.zattrs` (v2 Zarr specification) ",
      "and `zarr.json` (v3 Zarr specification) files, which is not allowed.",
      call. = FALSE
    )
  }
  attribute_file <- names(exists_attribute_files)[exists_attribute_files]
  attribute_path <- paste0(
    zarr_path,
    attribute_file
  )

  zattrs <- .read_json_file(attribute_path, s3_client, store = store)

  if (attribute_file == "zarr.json") {
    zattrs <- zattrs[["attributes"]]
  }

  # Normalize cases of empty named list vs empty list vs NULL
  if (length(zattrs) == 0L) {
    return(NULL)
  }

  return(zattrs)
}
