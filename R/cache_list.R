#' List cached files
#'
#' @export
#' @family cache
#' @examples \dontrun{
#' # list files in cache
#' cache_list()
#'
#' # List info for files
#' ## download some data first
#' tabledap('erdCinpKfmBT')
#' griddap('erdVHNchlamday',
#'  time = c('2015-04-01','2015-04-10'),
#'  latitude = c(18, 21),
#'  longitude = c(-120, -119)
#' )
#' 
#' (x <- cache_list())
#' cache_details(x$nc[1])
#' cache_details(x$csv[1])
#' cache_details(x$parquet[1])
#' cache_details()
#'
#' # delete files by name in cache
#' # cache_delete(x$nc[1])
#' # cache_delete(x$nc[2:3])
#' }
cache_list <- function() {
  path <- rrcache$cache_path_get()
  nc_files <- list.files(path, pattern = "\\.nc$")
  csv_files <- list.files(path, pattern = "\\.csv$")
  parquet_files <- list.files(path, pattern = "\\.parquet$")
  structure(list(nc = nc_files, csv = csv_files, parquet = parquet_files),
            class = "rerddap_cache")
}

#' @export
print.rerddap_cache <- function(x, ...) {
  cat("<rerddap cached files>", sep = "\n")
  cat(" NetCDF files: ", strwrap(x$nc, indent = 5), sep = "\n")
  cat(" CSV files: ", strwrap(x$csv, indent = 5), sep = "\n")
  cat(" Parquet files: ", strwrap(x$parquet, indent = 5), sep = "\n")
}
