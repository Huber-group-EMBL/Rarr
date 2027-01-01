parse_s3_path <- function(path) {
  if (!any(startsWith(path, c("http://", "https://", "s3://")))) {
    return(NULL)
  }
  if (grepl("amazonaws.com", path, fixed = TRUE)) {
    return(.url_parse_aws(path))
  }
  return(.url_parse_other(path))
}

#' @keywords internal
.url_parse_aws <- function(url) {
  if (grepl(pattern = "^https?://s3\\.", x = url, ignore.case = TRUE)) {
    ## path style address
    url_parts <- regmatches(
      url,
      regexec(
        "^https?://s3\\.([a-z0-9-]*)\\.amazonaws\\.com/?([a-z0-9\\.-]*)/(.*)",
        url,
        ignore.case = TRUE
      )
    )[[1L]]
    region <- url_parts[2L]
    bucket <- url_parts[3L]
    object <- url_parts[4L]
  } else if (
    grepl(
      pattern = "^https?://[a-z0-9\\.-]*\\.s3\\.",
      x = url,
      ignore.case = TRUE
    )
  ) {
    ## virtual-host style address
    tmp <- curl::curl_parse_url(url, params = FALSE)
    bucket <- sub(
      x = tmp$host,
      pattern = "^([a-z0-9\\.-]*)\\.s3.*",
      replacement = "\\1",
      ignore.case = TRUE
    )
    if (startsWith(tmp$path, "/")) {
      tmp$path <- substring(tmp$path, 2L)
    }
    object <- tmp$path
    region <- sub(
      x = tmp$host,
      pattern = "^.*\\.s3\\.([a-z0-9-]*)\\.amazonaws\\.com$",
      replacement = "\\1",
      ignore.case = TRUE
    )
  } else {
    # nocov start
    stop(
      "Unrecognized AWS S3 URL: '",
      url,
      "'. ",
      "Please report this at https://github.com/Huber-group-EMBL/Rarr/issues,",
      " including the URL you used.",
      call. = FALSE
    )
    # nocov end
  }

  res <- list(
    bucket = bucket,
    object = object,
    region = region,
    hostname = "https://s3.amazonaws.com"
  )
  return(res)
}

#' @keywords internal
.url_parse_other <- function(url) {
  parsed_url <- curl::curl_parse_url(url, params = FALSE)
  path_parts <- regmatches(
    parsed_url$path,
    regexec("^/?([a-z0-9:\\.-]*)/(.*)", parsed_url$path, ignore.case = TRUE)
  )[[1L]]
  bucket <- path_parts[2L]
  object <- path_parts[3L]
  hostname <- paste0(parsed_url$scheme, "://", parsed_url$host)

  if (!is.null(parsed_url$port)) {
    hostname <- paste0(hostname, ":", parsed_url$port)
  }

  res <- list(
    bucket = bucket,
    object = object,
    region = "auto",
    hostname = hostname
  )
  return(res)
}

#' This is a modified version of paws.storage:::get_credentials().  It is
#' included to prevent using the `:::` operator.  Look at that function if
#' things stop working.
#'
#' @param credentials Content stored at `.internal$config$credentials` in
#' an object created by `paws.storage::s3()`.
#'
#' @returns A credentials list to be reinserted into a `paws.storage` s3 object.
#' If no valid credentials are found this function will error, which is expected
#' and is caught by `.check_credentials`.
#'
#' @keywords internal
#' @noRd
.get_credentials <- function(credentials, signing_name = NULL) {
  for (provider in credentials$provider) {
    # Use `call_with_args` to call providers with only the arguments they use.
    creds <- .call_with_args(
      provider,
      c(as.list(credentials), list(signing_name = signing_name))
    )
    if (!is.null(creds)) {
      credentials$creds <- creds
      break
    }
  }
  return(credentials)
}

.call_with_args <- function(f, data) {
  args <- names(formals(f))
  if (is.null(args)) {
    return(f())
  }
  if (!all(args %in% names(data))) {
    stop("A parameter has no corresponding element in `data`.")
  }
  return(do.call(f, as.list(data)[args]))
}

.check_credentials <- function(s3_client, parsed_url) {
  test <- try(
    .get_credentials(s3_client$.internal$config$credentials),
    silent = TRUE
  )

  if (inherits(test, "try-error")) {
    s3_client <- s3(
      config = list(
        credentials = list(
          anonymous = TRUE
        ),
        region = parsed_url$region,
        endpoint = parsed_url$hostname,
        s3_force_path_style = TRUE
      )
    )
  }

  return(s3_client)
}


#' @importFrom paws.storage s3
.create_s3_client <- function(path) {
  parsed_url <- parse_s3_path(path)

  if (is.null(parsed_url)) {
    return(NULL)
  }
  s3_client <- s3(
    config = list(
      region = parsed_url$region,
      endpoint = parsed_url$hostname,
      s3_force_path_style = TRUE
    )
  )

  .check_credentials(s3_client, parsed_url)
}

.s3_object_exists <- function(s3_client, Bucket, Key) {
  head <- tryCatch(
    s3_client$head_object(
      Bucket = Bucket,
      Key = Key
    ),
    error = function(e) {
      if (e$status_code == 404L) {
        return(e)
      }
      stop(e)
    }
  )

  return(!inherits(head, "error"))
}

.s3_folder_exists <- function(s3_client, Bucket, Key) {
  exists <- s3_client$list_objects_v2(
    Bucket = Bucket,
    Prefix = Key
  )$KeyCount >
    0L
  return(exists)
}
