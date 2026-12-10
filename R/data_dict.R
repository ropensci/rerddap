#' Convert ERDDAP(TM) metadata to a data-dict data dictionary
#'
#' Builds a data dictionary in the
#' [data-dict.yaml](https://data-dict.tidyverse.org/) format (spec version
#' 0.1.0) from the metadata ERDDAP(TM) returns for a dataset. data-dict is a
#' YAML format from Posit and the tidyverse team for describing tables and
#' columns; tools such as querychat and the `data-dict` command line validator
#' read it.
#'
#' @export
#' @param x An object of class `info`, as returned by [info()]. This supplies
#'   all of the metadata: the dataset's global attributes and every
#'   variable's attributes.
#' @param data Optional. The result of a [griddap()] or [tabledap()] call
#'   made with `x`. When given, the dictionary describes only the columns
#'   that were downloaded, in the order they were downloaded, and every
#'   limit (column ranges, example values, and the time and space coverage
#'   in the dataset `details`) comes from the downloaded data only, never
#'   from the dataset-wide [info()] metadata. When `NULL` (the default),
#'   every variable in the dataset is described and limits come from the
#'   dataset-wide `actual_range` (or `valid_min`/`valid_max`) and coverage
#'   attributes.
#' @param file Optional path of a `.yaml` file to write the dictionary to.
#'   Writing requires the \pkg{yaml} package. data-dict tools expect the
#'   file to be called `data-dict.yaml`.
#' @param source Optional path to a Parquet file holding the data, recorded
#'   as the table's `source` so that the `data-dict` validator can check the
#'   dictionary against the data. Relative paths are resolved relative to
#'   `file`. Write the data with, for example,
#'   [nanoparquet::write_parquet()]. The Parquet file ERDDAP itself returns
#'   for `griddap(..., fmt = "parquet")` is not currently readable by the
#'   `data-dict` validator, so write your own copy of the data instead.
#' @param n_examples Number of example values to give for columns whose type
#'   needs examples (`string`, `number(id)`). Default: 5.
#'
#' @return A list with class `data_dict` that mirrors the YAML structure,
#'   returned invisibly if `file` is given.
#'
#' @details
#' ERDDAP metadata are mapped to data-dict as follows:
#'
#' * Dataset: `datasetID` becomes `name`, `title` becomes `label`,
#'   `summary` becomes `description`, and institution, creator, license,
#'   time and space coverage and the ERDDAP server become `details`. With
#'   `data`, the coverage is that of the extract (the observed ranges of its
#'   time, latitude and longitude columns); without it, the dataset-wide
#'   coverage attributes are used. The
#'   `origin` is the ERDDAP request URL when `data` is given, and otherwise
#'   the dataset's ERDDAP page. A `date_modified` (or `date_created`)
#'   attribute becomes the data `version`.
#' * The dataset is described as a single table named after the dataset ID.
#' * Variables (and, for griddap datasets, dimensions) become columns:
#'   `long_name` becomes `label`, `comment` becomes `description`, and
#'   attributes such as `standard_name`, `ioos_category`, `_FillValue` and
#'   `flag_meanings` are listed in `details`.
#' * Column types: a variable whose units are of the form
#'   "seconds since ..." is a `datetime` in UTC; a numeric variable is a
#'   `number(quantity)` with its ERDDAP `units`, unless its `cf_role` is set
#'   or its `ioos_category` is "Identifier", in which case it is a
#'   `number(id)`; a String variable is a `string`.
#' * griddap dimensions carry the `required` constraint, since a grid has
#'   no missing coordinates.
#'
#' data-dict requires example values for `string` and `number(id)`
#' columns, and ERDDAP metadata do not hold any. Without `data`, those
#' columns are given a name, label and description but no type, plus a
#' `todo` note; pass `data` to type them fully. When no range is known for
#' a `number(quantity)` or `datetime` column, an open range
#' (`[-.inf, .inf]`) is used and a `todo` note added. With `data`, this
#' includes a column whose downloaded values are all missing: its range is
#' left open rather than filled in from the dataset-wide metadata.
#'
#' Note that [griddap()] returns time as character strings;
#' convert the column to date-times before writing the data to Parquet if
#' you want the `data-dict` validator to check it against the dictionary.
#'
#' @references data-dict specification: <https://data-dict.tidyverse.org/>
#' @seealso [info()], [griddap()], [tabledap()]
#' @examples \dontrun{
#' # metadata only
#' out <- info("erdCinpKfmBT")
#' dd <- as_data_dict(out)
#' str(dd, max.level = 2)
#'
#' # describe the data actually downloaded, and write data-dict.yaml
#' res <- tabledap(out,
#'   fields = c("station", "time", "latitude", "longitude", "depth",
#'              "Panulirus_interruptus_Mean_Density"),
#'   "time>=2007-06-24", "time<=2007-07-01")
#' as_data_dict(out, data = res, file = file.path(tempdir(), "data-dict.yaml"))
#'
#' # griddap
#' sst_info <- info("erdMH1chla8day")
#' chl <- griddap(sst_info, time = c("2015-01-01", "2015-01-01"),
#'   latitude = c(21, 20), longitude = c(10, 11), fields = "chlorophyll")
#' as_data_dict(sst_info, data = chl)
#' }
as_data_dict <- function(x, data = NULL, file = NULL, source = NULL,
                         n_examples = 5) {
  if (!inherits(x, "info")) {
    cli::cli_abort("{.arg x} must be an {.cls info} object from {.fn info}.")
  }
  if (!is.numeric(n_examples) || length(n_examples) != 1 || n_examples < 1) {
    cli::cli_abort("{.arg n_examples} must be a single positive number.")
  }
  df <- dd_data_frame(data)
  global <- x$alldata$NC_GLOBAL
  dataset_id <- attr(x, "datasetid")
  type <- attr(x, "type")
  dims <- if (identical(type, "griddap")) dimvars(x) else character(0)

  col_names <- if (is.null(df)) {
    unique(c(dims, x$variables$variable_name))
  } else {
    names(df)
  }
  columns <- lapply(col_names, function(nm) {
    dd_column(nm, x$alldata[[nm]], df[[nm]], is_dim = nm %in% dims,
              n_examples = n_examples, has_data = !is.null(df))
  })

  table <- list(name = dataset_id)
  if (!is.null(source)) table$source <- list(parquet = source)
  table$columns <- columns

  origin <- if (!is.null(data) && !is.null(attr(data, "url"))) {
    attr(data, "url")
  } else {
    paste0(sub("/$", "", x$base_url), "/", type, "/", dataset_id, ".html")
  }

  dd <- list(`$version` = "0.1.0",
             `$learn_more` = "https://data-dict.tidyverse.org/")
  version_date <- dd_version_date(global)
  if (!is.null(version_date)) dd$version <- list(date = version_date)
  dd$name <- dataset_id
  dd$label <- dd_attr(global, "title")
  dd$description <- dd_attr(global, "summary")
  coverage <- if (is.null(df)) NULL else dd_extract_coverage(columns, x$alldata)
  dd$details <- dd_global_details(global, x$base_url, coverage)
  dd$origin <- origin
  dd$tables <- list(table)
  dd <- dd_compact(dd)
  class(dd) <- c("data_dict", "list")

  if (!is.null(file)) {
    if (!requireNamespace("yaml", quietly = TRUE)) {
      cli::cli_abort(c("Writing a data-dict file needs the {.pkg yaml} package.",
                       i = "Install it with {.code install.packages(\"yaml\")}."))
    }
    yaml::write_yaml(unclass(dd), file)
    return(invisible(dd))
  }
  dd
}

#' @export
print.data_dict <- function(x, ...) {
  cat("<data-dict> ", x$name, "\n", sep = "")
  if (!is.null(x$label)) cat("  ", x$label, "\n", sep = "")
  for (tbl in x$tables) {
    cat("  Table: ", tbl$name, " (", length(tbl$columns), " columns)\n",
        sep = "")
    for (col in tbl$columns) {
      cat(sprintf("    %-30s %s\n", col$name,
                  if (is.null(col$type)) "<untyped>" else col$type))
    }
  }
  invisible(x)
}

# --- helpers -----------------------------------------------------------------

# the data frame inside a griddap()/tabledap() result, or NULL
dd_data_frame <- function(data) {
  if (is.null(data)) return(NULL)
  if (inherits(data, "griddap_nc")) return(as.data.frame(data$data))
  if (is.data.frame(data)) return(as.data.frame(data))
  cli::cli_abort(
    "{.arg data} must be the result of {.fn griddap} or {.fn tabledap}.")
}

# value of an ERDDAP attribute as a string, or NULL
dd_attr <- function(attrs, name) {
  if (is.null(attrs)) return(NULL)
  val <- attrs$value[attrs$attribute_name == name]
  if (length(val) == 0 || is.na(val[1]) || !nzchar(val[1])) return(NULL)
  val[1]
}

# numeric vector from a comma separated ERDDAP attribute, or NULL
dd_attr_num <- function(attrs, name) {
  val <- dd_attr(attrs, name)
  if (is.null(val)) return(NULL)
  out <- suppressWarnings(as.numeric(trimws(strsplit(val, ",")[[1]])))
  if (anyNA(out)) return(NULL)
  out
}

# drop NULL entries from a list
dd_compact <- function(x) x[!vapply(x, is.null, logical(1))]

dd_version_date <- function(global) {
  for (nm in c("date_modified", "date_created")) {
    val <- dd_attr(global, nm)
    if (!is.null(val)) {
      d <- substr(val, 1, 10)
      if (!is.na(as.Date(d, format = "%Y-%m-%d", optional = TRUE))) return(d)
    }
  }
  NULL
}

# coverage lines computed from the extract's time/latitude/longitude columns
dd_extract_coverage <- function(columns, alldata) {
  lines <- character(0)
  for (col in columns) {
    rng <- col$range
    if (is.null(rng) || any(vapply(rng, function(r) is.numeric(r) &&
                                     is.infinite(r), logical(1)))) next
    std <- dd_attr(alldata[[col$name]], "standard_name")
    what <- if (identical(col$type, "datetime")) "Time" else
      if (identical(std, "latitude")) "Latitude" else
        if (identical(std, "longitude")) "Longitude" else NULL
    if (is.null(what)) next
    lines <- c(lines, sprintf("- %s coverage of this extract: %s to %s",
                              what, rng[[1]], rng[[2]]))
  }
  lines
}

dd_global_details <- function(global, base_url, coverage = NULL) {
  fields <- c(institution = "Institution", creator_name = "Creator",
              creator_url = "Creator URL", license = "License",
              time_coverage_start = "Time coverage start",
              time_coverage_end = "Time coverage end",
              geospatial_lat_min = "Latitude min",
              geospatial_lat_max = "Latitude max",
              geospatial_lon_min = "Longitude min",
              geospatial_lon_max = "Longitude max",
              infoUrl = "More information", references = "References")
  if (!is.null(coverage)) {
    # dataset-wide coverage does not describe an extract
    fields <- fields[!grepl("^(time_coverage|geospatial)_", names(fields))]
  }
  lines <- character(0)
  for (nm in names(fields)) {
    val <- dd_attr(global, nm)
    if (!is.null(val)) {
      lines <- c(lines, sprintf("- %s: %s", fields[[nm]], dd_one_line(val)))
    }
  }
  lines <- c(lines, coverage, sprintf("- ERDDAP server: %s", base_url))
  paste(lines, collapse = "\n")
}

dd_one_line <- function(x) gsub("\\s*\n\\s*", " ", trimws(x))

dd_var_details <- function(attrs) {
  keep <- c("standard_name", "ioos_category", "_FillValue", "missing_value",
            "valid_min", "valid_max", "flag_values", "flag_meanings",
            "cf_role", "positive", "references")
  lines <- character(0)
  for (nm in keep) {
    val <- dd_attr(attrs, nm)
    if (!is.null(val)) {
      lines <- c(lines, sprintf("- %s: %s", nm, dd_one_line(val)))
    }
  }
  if (length(lines) == 0) return(NULL)
  paste(c("ERDDAP attributes:", lines), collapse = "\n")
}

# n evenly spaced values from the sorted unique values of x
dd_examples <- function(x, n) {
  u <- sort(unique(x[!is.na(x)]))
  if (is.numeric(u)) u <- u[is.finite(u)]
  if (length(u) == 0) return(NULL)
  idx <- unique(round(seq(1, length(u), length.out = min(n, length(u)))))
  as.list(u[idx])
}

dd_is_time <- function(attrs, nm) {
  units <- dd_attr(attrs, "units")
  !is.null(units) && grepl("since", units, fixed = TRUE)
}

# observed range of a time column as zoneless UTC strings, or NULL
dd_time_range <- function(values, attrs, fallback = TRUE) {
  secs <- NULL
  if (!is.null(values)) {
    if (inherits(values, "POSIXt")) {
      secs <- as.numeric(values)
    } else if (is.character(values)) {
      secs <- as.numeric(as.POSIXct(values, format = "%Y-%m-%dT%H:%M:%S",
                                    tz = "UTC"))
    }
    secs <- secs[is.finite(secs)]
    if (length(secs) == 0) secs <- NULL
  }
  units <- dd_attr(attrs, "units")
  if (is.null(secs) && fallback && !is.null(units) &&
      grepl("^seconds since 1970-01-01", units)) {
    secs <- dd_attr_num(attrs, "actual_range")
  }
  if (is.null(secs)) return(NULL)
  rng <- as.POSIXct(range(secs), origin = "1970-01-01", tz = "UTC")
  as.list(format(rng, "%Y-%m-%dT%H:%M:%S", tz = "UTC"))
}

# observed numeric range, or NULL
dd_num_range <- function(values, attrs, fallback = TRUE) {
  if (!is.null(values) && is.numeric(values)) {
    v <- values[is.finite(values)]
    if (length(v) > 0) return(as.list(range(v)))
  }
  if (!fallback) return(NULL)
  rng <- dd_attr_num(attrs, "actual_range")
  if (length(rng) == 2) return(as.list(sort(rng)))
  lo <- dd_attr_num(attrs, "valid_min")
  hi <- dd_attr_num(attrs, "valid_max")
  if (length(lo) == 1 && length(hi) == 1) return(list(lo, hi))
  NULL
}

dd_column <- function(nm, attrs, values, is_dim, n_examples,
                      has_data = FALSE) {
  col <- list(name = nm)
  if (is.null(attrs)) {
    col$todo <- "Not found in the ERDDAP metadata; describe this column."
    return(col)
  }
  col$label <- dd_attr(attrs, "long_name")
  col$description <- dd_attr(attrs, "comment")
  col$details <- dd_var_details(attrs)

  erddap_type <- attrs$data_type[attrs$row_type %in% c("variable",
                                                         "dimension")][1]
  is_string <- (!is.na(erddap_type) && erddap_type %in% c("String", "char")) ||
    (!is.null(values) && is.character(values) && !dd_is_time(attrs, nm))
  todo <- NULL

  if (dd_is_time(attrs, nm)) {
    col$type <- "datetime"
    col$time_zone <- "UTC"
    col$range <- dd_time_range(values, attrs, fallback = !has_data)
  } else if (is_string) {
    ex <- dd_examples(values, n_examples)
    if (is.null(ex)) {
      todo <- if (has_data) {
        "All downloaded values are missing; add `type: string` and `examples`."
      } else {
        "Add `type: string` and `examples` (pass `data` to as_data_dict())."
      }
    } else {
      col$type <- "string"
      col$examples <- lapply(ex, as.character)
    }
  } else if (!is.null(dd_attr(attrs, "cf_role")) ||
             identical(dd_attr(attrs, "ioos_category"), "Identifier")) {
    ex <- dd_examples(values, n_examples)
    if (is.null(ex)) {
      todo <- if (has_data) {
        "All downloaded values are missing; add `type: number(id)` and `examples`."
      } else {
        "Add `type: number(id)` and `examples` (pass `data` to as_data_dict())."
      }
    } else {
      col$type <- "number(id)"
      col$examples <- ex
    }
  } else {
    col$type <- "number(quantity)"
    col$units <- dd_attr(attrs, "units")
    col$range <- dd_num_range(values, attrs, fallback = !has_data)
  }

  if (!is.null(col$type) && is.null(col$range) &&
      col$type %in% c("datetime", "number(quantity)")) {
    col$range <- list(-Inf, Inf)
    todo <- if (has_data) {
      "All downloaded values are missing, so the range is unknown."
    } else {
      "The observed range is unknown; replace the open range."
    }
  }
  if (is_dim && !is.null(col$type)) col$constraints <- list("required")
  col$todo <- todo

  # data-dict key order: name, label, description, details, type, ...
  ord <- c("name", "label", "description", "details", "type", "units",
           "time_zone", "constraints", "range", "examples", "todo")
  dd_compact(col[intersect(ord, names(col))])
}
