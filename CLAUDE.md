# CLAUDE.md

Guidance for Claude Code working **on** the rerddap package source. rerddap is the rOpenSci R client for ERDDAP(TM) servers — `info()`, `griddap()`, `tabledap()`, search, caching, conversions. R >= 4.0.

## Skill vs. this file

`inst/agentic-skills/SKILL.md` (installed with the package) is LLM-targeted guidance for *writing user code that calls rerddap*. When helping a user *use* rerddap, defer to the skill. **This file is for working on the package source itself.** When you add, remove, or change a user-facing feature (new export, argument, return class, error behavior), update `SKILL.md` in the same change and bump its `metadata.version` to the package version.

## Commands

```r
devtools::document()     # roxygen2 -> man/, NAMESPACE
devtools::load_all()     # load for interactive testing
devtools::run_examples(run = TRUE)   # exercise @examples (see Testing note below)
```

```bash
R CMD build .
_R_CHECK_CRAN_INCOMING_=FALSE R CMD check --as-cran --no-manual rerddap_*.tar.gz
```

`Makefile` targets wrap these (`make doc`, `make build`, `make check`, `make test`, `make readme`). CI (`.github/workflows/R-CMD-check.yaml`, `R-check.yml`, `rhub.yaml`, `test-coverage.yaml`) runs `R CMD check` across platforms plus `test-coverage.yaml` — despite that workflow's name, there is **no `tests/testthat` directory in this repo**. Coverage/testing currently comes entirely from roxygen `@examples`, most of which are wrapped in `\dontrun{}` or gated by a `try()`/server-availability check so `R CMD check` doesn't fail when a live ERDDAP server is unreachable. Treat `devtools::test()` as a no-op until a real suite exists.

## Codebase Shape (`R/`)

- `grid.R` / `table.R` — `griddap()` / `tabledap()`, by far the largest and densest files; each also carries the private helpers that build/parse the request URL (`parse_args`, `check_dims`, `fix_dims`, `field_handler`) and do the actual HTTP fetch + disk cache lookup (`erd_up_GET` / `erd_tab_GET`, `gen_key`).
- `info.R` — `info()`, the required first call for any `griddap()`/`tabledap()` request; also `table_or_grid()`, which auto-detects a dataset's protocol type by checking whether its ID is in the server's tabledap index.
- `search.R` / `search_adv.R` / `global_search.R` — `ed_search()`, `ed_search_adv()`, `global_search()` (search across a list of servers).
- `estimate_griddap_size.R` — metadata-only request-size estimator; see "Duplicated in rerddapUtils" below.
- `cache_setup.R` / `cache_list.R` / `cache_details.R` / `cache_delete.R` / `cache_paths.R` — disk cache built on `hoardr`; `.onLoad` (in `on_load.R`) creates the package-level `rrcache` object (default: a tempdir).
- `default-url.R` — `eurl()`, the default-server resolver (`RERDDAP_DEFAULT_URL` env var override).
- `convert_time.R` / `convert_units.R` / `fipscounty.R` / `keywords.R` — thin wrappers around ERDDAP's `/convert/*` web services.
- `colors.R` — bundled `cmocean` palette data (`colors` object), used by downstream packages (plotdap) more than by rerddap itself.
- `utils.R` — `dimvars()`, `getvar()`, `getvars()`, etc. **This exact helper set is independently re-implemented (copy, not shared) in rerddapXtracto's and rerddapUtils's own `utils.R`.** A bug fix here doesn't propagate — check the sibling packages' repos too.
- `version.R` — `version()`, queries `/erddap/version`; gates `fmt = "parquet"` support (requires ERDDAP >= 2.25) in `grid.R`/`table.R`.

## Network Error Handling

All `crul` GET calls that used to call `quit()` on failure (`grid.R`, `table.R`, `fipscounty.R`, `keywords.R`, `convert_time.R`, `convert_units.R`, `servers.R`, `version.R`, `erddap_GET()` in `zzz.r`) now raise `cli::cli_abort(..., class = "rerddap_http_error", parent = e)` as of 1.3.1. Follow that pattern in new code — never `quit()`. HTTP error *responses* from the server (status > 201) still go through `err_handle()`/`err_handle2()` in `zzz.r`, which use plain `stop()` with the server's message.

## Duplicated in rerddapUtils

`estimate_griddap_size()` is near-byte-identical between this package and `rerddapUtils` — the two definitions have already drifted from a shared original. If you fix a bug or add a feature here, check `rerddapUtils::estimate_griddap_size()` for the same issue.

## Packaging Notes

- `Roxygen: list(markdown = TRUE)` — docs use markdown roxygen syntax.
- No formatter/linter config (no `air.toml`, no `.lintr`) — match surrounding style by hand.
- `codemeta.json` is present and should be regenerated (`codemetar::write_codemeta()`) after DESCRIPTION changes, per rOpenSci convention.
- This is an rOpenSci-reviewed package — non-trivial API changes should consider backward compatibility and CRAN policy (see `cran-comments.md` for the current submission's notes).
