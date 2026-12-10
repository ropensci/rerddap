---
name: rerddap
description: Help users write correct R code with rerddap to search, retrieve, cache, or convert oceanographic and environmental data from ERDDAP(TM) servers. Use when users need to call info(), griddap(), tabledap(), ed_search(), ed_search_adv(), global_search(), estimate request size, manage the rerddap cache, point at a non-default ERDDAP server, convert times/units/FIPS codes/keywords via rerddap's convert_* helpers, or write a data-dict.yaml data dictionary from ERDDAP metadata (as_data_dict()).
metadata:
  author: Roy Mendelssohn (@rmendels)
  version: "1.3.1"
license: MIT
---

rerddap is a general purpose R client for ERDDAP(TM) servers — servers that serve gridded data (`griddap`) and tabular data (`tabledap`), mostly NOAA earth-science datasets.

## Required Workflow: Write the Script, Get Approval, Then Run

**Never just fetch a result.** Every rerddap call you make on the user's behalf — including "quick" exploratory ones like `info()`, `ed_search()`, or `version()` — must go through a saved R script that the user has seen and approved. A number, table, or plot you report must always be traceable to a script file the user can re-run. Follow these steps every time:

1. **Write the code to a file first.** Save a complete, self-contained R script in the user's working directory (e.g. `rerddap_<short-task-name>.R`; ask if they prefer another location). It must run top-to-bottom in a fresh R session: `library(rerddap)` and any other packages, every argument written out, nothing relying on objects from an earlier interactive session.
2. **Show the code and ask for approval.** Display the full script and its path, say briefly what it will request (server, dataset, region, time range, and the `estimate_griddap_size()` figure for any `griddap()` request), and wait for an explicit yes. Do not run anything before that.
3. **Run exactly what was saved.** Once approved, run the saved file itself (e.g. `Rscript rerddap_<task>.R`, or `source()` it) — never a retyped or edited copy. If the code needs any change (an error, a wrong range, a user request), edit the file, show the change, and ask for approval again before re-running.
4. **Report results with their source.** When you give results, name the script that produced them, and the output files it wrote.

Make each script reproducible:

- **Header comment:** purpose, date written, and the dataset ID(s) and server used.
- **Pin the server:** pass `url = '...'` explicitly to every call (or set `Sys.setenv(RERDDAP_DEFAULT_URL = ...)` at the top of the script) rather than relying on whatever the default happens to be.
- **Pin the time range:** avoid `'last'` in a script meant to be reproducible — it returns different data on every run. If the user wants the latest data, resolve it once, then write the actual date into the script (keep a comment noting it was the latest value on that date).
- **Save outputs to files** (`write.csv()`, `saveRDS()`, `ggsave()`, etc.) with the paths written in the script, rather than only printing them to the console.
- **Record the environment:** end the script with `sessionInfo()` (or at least `packageVersion('rerddap')`) so the package versions used are on record.
- **One analysis, one script:** when a follow-up step builds on earlier results, extend the same script (or `source()` the earlier one) so the whole chain still runs end to end; don't leave the pipeline split across ad-hoc calls.

## Core Principle: info() Before Data

`griddap()` and `tabledap()` need exact dimension names, variable names, and actual data ranges — these come from `info()`, never from guessing. Both functions accept the `info` object directly (skips a re-fetch of metadata).

```r
library(rerddap)

# ALWAYS start here
out <- info('erdMH1chla8day')
print(out)          # summary: dimensions (with ranges) and variables (with units/range)
out$variables        # data.frame of data variables, types, actual_range
out$alldata$time     # full attribute list for a specific dimension or variable

# pass the info object straight into griddap()/tabledap()
chl <- griddap(out,
  time      = c('2020-01-01', '2020-01-10'),
  latitude  = c(30, 40),
  longitude = c(-130, -120),
  fields    = 'chlorophyll'
)
```

**Wrong pattern:** calling `griddap(datasetid, ...)` with dimension names/ranges guessed from memory or a website. This throws `"Some input dimensions (...) don't match those in dataset"` or `"...outside data range"`. Always `print(out)` (or inspect `out$alldata`) first to get the real dimension names and ranges — they vary per dataset (e.g. `time`/`latitude`/`longitude` vs. ROMS-style `time`/`xi_rho`/`eta_rho`).

## Discovering Datasets

```r
# free-text search on the default ERDDAP (griddap datasets by default)
ed_search(query = 'chlorophyll')
ed_search(query = 'chlorophyll', which = 'tabledap')

# advanced search: bounding box, time range, protocol, institution, keywords...
ed_search_adv(
  query = 'temperature', protocol = 'griddap',
  minLat = 30, maxLat = 50, minLon = -140, maxLon = -110,
  minTime = '2020-01-01T00:00:00Z', maxTime = '2020-02-01T00:00:00Z'
)

# search many ERDDAP servers at once for the same query
servers()$url                                     # curated list of known ERDDAP servers
global_search('sea surface temperature', servers()$url[1:5], 'griddap')

# list every dataset of a given type on a server
ed_datasets('griddap')
ed_datasets('tabledap')
```

## griddap(): Gridded Data

- Every dimension argument must be length 2, even for a single value: `c(x, x)`.
- `'last'` (or any string containing it) grabs the most recent value on that dimension.
- `stride` subsamples; order follows the dimension order shown by `print(out)`.
- `fmt`: `"nc"` (default, via ncdf4), `"csv"`, or `"parquet"` (needs ERDDAP >= 2.25 — check with `version(url)`).
- `store`: `disk()` (default, cached on disk) or `memory()`. **`memory()` only takes effect with `fmt = "csv"`** — for `"nc"` and `"parquet"` it is silently forced back to `disk()` because those files must be written to disk.
- `read = FALSE`: download (and cache) the file but don't read it into R — use for large requests, then read pieces yourself with `ncdf4` from `attr(x, 'path')`.
- `callopts`: curl options passed to `crul`, e.g. `callopts = list(timeout = 120)`.

```r
out <- info('erdVHNchlamday')

griddap(out,
  time      = c('2015-04-01', '2015-04-10'),
  latitude  = c(18, 21),
  longitude = c(-120, -119),
  fields    = 'chlorophyll'
)

# open-ended: most recent time step available
griddap(out, time = c('last', 'last'), latitude = c(18, 21), longitude = c(-120, -119))

# subsample: stride order matches the dims listed in print(out)
griddap(out,
  time = c('2015-04-01', '2015-04-30'), latitude = c(18, 30), longitude = c(-130, -110),
  stride = c(2, 4, 4)
)

# read into memory instead of caching to disk (csv only; nc/parquet always go to disk)
griddap(out, time = c('2015-04-01', '2015-04-10'), latitude = c(18, 21),
  longitude = c(-120, -119), fmt = 'csv', store = memory())

# large request: fetch to the cache but don't read into R
big <- griddap(out, time = c('2015-01-01', '2015-12-31'), latitude = c(18, 30),
  longitude = c(-130, -110), read = FALSE)
attr(big, 'path')   # netCDF file to open with ncdf4 and read piecemeal
```

## tabledap(): Tabular Data

- Query constraints are quoted strings, operator inline: `'field OP value'`, `OP` one of `=`, `!=`, `=~` (regex), `<`, `<=`, `>`, `>=`.
- `fields` selects columns to return.
- `distinct`, `orderby`, `orderbymax`/`orderbymin`/`orderbyminmax` push sorting/dedup to the server.
- `units`: `'udunits'` (e.g. `degree_C`) or `'ucum'` (e.g. `Cel`).
- `fmt`: `"csv"` (default) or `"parquet"` (needs ERDDAP >= 2.25) — no `"nc"` option for tabledap.
- `store`: `disk()` (default) or `memory()`; `callopts` passes curl options.

```r
tabledap('erdCinpKfmBT',
  fields = c('longitude', 'latitude', 'Aplysia_californica_Mean_Density'),
  'time>=2006-08-24'
)

# regex constraint
tabledap('erdCinpKfmT', 'station=~"^N.*"')

# server-side sort + dedupe
tabledap('sg114_3', fields = c('longitude', 'latitude', 'trajectory'),
  'time>=2008-12-05', distinct = TRUE)
```

**Wrong pattern:** writing constraints as separate `key =` arguments (`tabledap(id, time = '2020-01-01')`) — that's not how tabledap takes constraints. Pass them as quoted strings in `...`: `tabledap(id, 'time>=2020-01-01')`.

## Before You Download: estimate_griddap_size()

Wide time/space `griddap()` requests can be many GB and blow past ERDDAP server limits. `estimate_griddap_size()` (exported as of rerddap 1.3.1; in 1.3.0 call it as `rerddap:::estimate_griddap_size()`) uses only `info()` metadata — no network request beyond the `info()` call — to estimate point counts and bytes per variable before you fetch anything. It also accepts `fields` and `stride` with the same meaning as in `griddap()`.

```r
out <- info('erdMH1chla8day')
estimate_griddap_size(out,
  latitude  = c(30, 50),
  longitude = c(-140, -110),
  time      = c('2020-01-01', '2020-12-31')
)
# prints a per-dimension breakdown (points, stride, spacing source) and total
# bytes per requested variable; returns the same info invisibly for scripting
```

If a dimension's spacing can't be inferred from the dataset's metadata, it warns and assumes 1 point for that dimension — override with `spacing = list(<dim> = <value>)` (use `time_sec` for the time dimension).

## Caching

`griddap()`/`tabledap()` results are cached to disk by default, keyed by an MD5 hash of the full request URL — an identical call in a later session reads from disk instead of re-hitting the server.

```r
cache_setup(temp_dir = TRUE)   # use a session-only temp cache (skips interactive path prompt)
cache_info()                   # cache path + file count
cache_list()                   # nc, csv & parquet files currently in cache
cache_details(chl)             # size + summary for one cached result (or cache_details() for all)
cache_delete(chl)              # delete the file(s) behind one griddap()/tabledap() result
cache_delete_all()             # wipe the whole cache
```

Don't hand-roll your own caching layer around rerddap calls — repeated identical requests are already free after the first fetch.

## Non-Default ERDDAP Servers

Every function takes a `url` argument (default `eurl()`, which is `https://upwell.pfeg.noaa.gov/erddap/` unless the `RERDDAP_DEFAULT_URL` environment variable is set). Point at any other ERDDAP server the same way:

```r
servers()                                       # data.frame of known public ERDDAP servers
ed_search('temperature', url = 'http://erddap.marine.ie/erddap/')
info('IMI_CONN_2D', url = 'http://erddap.marine.ie/erddap/')

# set a session/project-wide default instead of passing url= everywhere
Sys.setenv(RERDDAP_DEFAULT_URL = 'https://coastwatch.pfeg.noaa.gov/erddap/')
eurl()   # reflects the env var once set (include the trailing slash)

version('https://coastwatch.pfeg.noaa.gov/erddap/')   # server's ERDDAP version, e.g. before fmt = 'parquet'

# info() passes extra named args to crul as curl options (also used for its dataset-type lookup)
info('erdMH1chla8day', timeout = 60)
```

## Output Objects

- `info()` → class `info`: `list(variables, alldata, base_url)`, `print.info` shows dims/vars.
- `griddap()` → class `griddap_nc` (`list(summary, data)`), `griddap_csv` (a `data.frame`), or `griddap_parquet` (also `list(summary, data)`, and it **also inherits from `griddap_nc`**, so test with `inherits(x, 'griddap_nc')` to cover both; the parquet class was added in 1.3.1 — earlier versions returned plain `griddap_nc`). Attrs `datasetid`, `path`, `url`. Use `x$data` for the data.frame.
- `tabledap()` → class `tabledap` (a `data.frame` subclass); attrs `datasetid`, `path`, `url`, `units`.

```r
attr(chl, 'datasetid'); attr(chl, 'path'); attr(chl, 'url')   # metadata lives in attributes
browse(chl)                                                    # open the dataset's ERDDAP info page
```

## Data Dictionaries: as_data_dict()

`as_data_dict()` (new in 1.3.1) turns `info()` metadata into a [data-dict.yaml](https://data-dict.tidyverse.org/) data dictionary (spec 0.1.0, the Posit/tidyverse format that querychat reads). It returns a `data_dict` list, and it writes YAML only when `file` is given; writing needs the `yaml` package (Suggests). It makes no network request.

```r
out <- info('erdCinpKfmBT')
as_data_dict(out)                          # all variables; ranges from actual_range
res <- tabledap(out, fields = c('station', 'time', 'depth'), 'time>=2007-06-24', 'time<=2007-07-01')
as_data_dict(out, data = res,              # only downloaded columns; observed ranges/examples
             file = 'data-dict.yaml', source = 'data.parquet')
```

- With `data`, every limit describes the extract only: column ranges, examples, and the time/space coverage in the dataset `details`. Dataset-wide `info()` limits are never used. A column that is all missing in the extract gets an open range (`[-.inf, .inf]`) plus a `todo`.
- Without `data`, String and identifier columns are left untyped and carry a `todo` (the spec requires `examples`, which come only from data). Pass `data` for a complete dictionary.
- `source` must be a Parquet file you write yourself, e.g. with `nanoparquet::write_parquet()`. The data-dict validator cannot read ERDDAP's own parquet output, and the time column from `griddap()` is character, so convert it with `as.POSIXct(..., tz = 'UTC')` first.

## Error Handling

As of rerddap 1.3.1, network failures (server unreachable, curl error) raise a classed error, `rerddap_http_error`, instead of ending the R session. Catch it specifically so other errors still surface:

```r
res <- tryCatch(
  griddap(out, time = c('last', 'last'), latitude = c(18, 21), longitude = c(-120, -119)),
  rerddap_http_error = function(e) {
    message('ERDDAP request failed: ', conditionMessage(e))
    NULL
  }
)
```

Request errors the server *did* answer (bad dimension names, out-of-range values) are ordinary `stop()` errors, not `rerddap_http_error`. **Wrong pattern (pre-1.3.1 advice):** relying on rerddap never returning control after a network failure — older versions called `quit()`, new code should use `tryCatch()`.

## Valid Values for ed_search_adv()

rerddap ships character vectors of valid values for `ed_search_adv()` arguments, taken from a snapshot of the default server (other servers may differ): `institutions`, `ioos_categories`, `keywords`, `longnames`, `standardnames`, `variablenames`.

```r
grep('sea_surface', standardnames, value = TRUE)
ed_search_adv(standard_name = 'sea_surface_temperature', protocol = 'griddap')
```

## Conversion Helpers

```r
convert_time(n = 473472000)                       # unix seconds -> ISO 8601 string
convert_time(isoTime = '1985-01-02T00:00:00Z')    # validate/normalize an ISO 8601 string
convert_time(n = 473472000, method = 'web')        # same, via the ERDDAP server's own converter

convert_units(udunits = 'degree_C meter-1')        # UDUNITS -> UCUM
convert_units(ucum = 'Cel.m-1')                    # UCUM -> UDUNITS

fipscounty(code = '06053')                         # FIPS code -> county name
fipscounty(county = 'CA, Monterey')                # county name -> FIPS code

key_words(cf = 'air_pressure')                     # CF standard name -> GCMD science keyword
```

## Common Mistakes

| Mistake | Fix |
|---|---|
| Running rerddap calls directly and reporting the answer | Write a script file, show it, get approval, then run that file (see Required Workflow) |
| Using `time = c('last', 'last')` in a script meant to be reproducible | Resolve the latest date once and write it into the script |
| Calling `griddap()`/`tabledap()` with dimension names/ranges guessed instead of read from `info()` | Always `print(out)` or inspect `out$alldata` first |
| Dimension arg of length 1, e.g. `time = '2020-01-01'` | All dims are length-2: `c('2020-01-01', '2020-01-01')` for a single value |
| tabledap constraint written as a named argument, `time = '>=2020-01-01'` | Constraints are quoted strings in `...`: `'time>=2020-01-01'` |
| Large `griddap()` bounding box / time range with `stride = 1` | Run `estimate_griddap_size()` first, or set `stride` to subsample |
| Assuming `fmt = 'parquet'` always works | Requires ERDDAP >= 2.25 on that server; both functions `stop()` otherwise |
| `griddap(..., store = memory())` with the default `fmt = 'nc'`, expecting nothing on disk | `memory()` only applies to `fmt = 'csv'`; nc/parquet are always written to the cache |
| Checking `class(x)[1] == 'griddap_nc'` | Use `inherits(x, 'griddap_nc')` — parquet results are `griddap_parquet` first |
| Wrapping calls in `try()` and treating any error as a network outage | Catch `rerddap_http_error` specifically with `tryCatch()` |
| Re-running an identical expensive request every session expecting it to hit the network | It's already disk-cached by URL+args hash; check `cache_list()`/`cache_info()` before assuming otherwise |

## Quick Reference

| Task | Function |
|---|---|
| Dataset metadata (dims, vars, ranges) | `info()` |
| Search by keyword | `ed_search()` |
| Search by bounding box / time / protocol / institution | `ed_search_adv()` |
| Search many ERDDAP servers at once | `global_search()` |
| List all datasets of a type on a server | `ed_datasets()` |
| List known ERDDAP servers | `servers()` |
| Fetch gridded data | `griddap()` |
| Fetch tabular data | `tabledap()` |
| Estimate download size before fetching | `estimate_griddap_size()` |
| Open a dataset's info page in the browser | `browse()` |
| Metadata -> data-dict.yaml data dictionary | `as_data_dict()` |
| Cache management | `cache_setup()`, `cache_info()`, `cache_list()`, `cache_details()`, `cache_delete()`, `cache_delete_all()` |
| Time conversion | `convert_time()` |
| Units conversion (UDUNITS <-> UCUM) | `convert_units()` |
| FIPS county code <-> name | `fipscounty()` |
| CF standard name -> GCMD keyword | `key_words()` |
| ERDDAP version of a server (parquet needs >= 2.25) | `version()` |
| Valid values for `ed_search_adv()` arguments | `institutions`, `ioos_categories`, `keywords`, `longnames`, `standardnames`, `variablenames` |
| Default/custom server URL | `eurl()`, `Sys.setenv(RERDDAP_DEFAULT_URL = ...)` |
