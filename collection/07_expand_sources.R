source("collection/setup.R")

# A Crossref filter can return an alias in place of the requested DOI.
# Split a conflicting batch so the other records still receive exact DOI checks.
resolve_batch <- function(ids) {
  rows <- lookup_crossref(ids, fetch = TRUE)
  if (
    !any(rows$detail == "Truncated or conflicting Crossref batch") ||
      length(ids) == 1L
  ) {
    return(rows)
  }
  halves <- split(ids, seq_along(ids) <= length(ids) / 2)
  purrr::map(halves, resolve_batch) |> purrr::list_rbind()
}

repair_metadata <- function(path) {
  records <- read_source(path)
  pending <- records$doi[
    records$detail == "Truncated or conflicting Crossref batch"
  ]
  if (!length(pending)) {
    return(invisible(NULL))
  }
  found <- resolve_batch(pending)
  good <- subset(found, crossref_status == "complete")
  records[match(good$doi, records$doi), names(good)] <- good
  write_table(records, path)
  write_metadata_receipts()
}

cache_dir <- project_file("private-data", "expansion")
baseline <- source_dir
source_dir <- project_file("data", "expansion")
dir.create(source_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(cache_dir, recursive = TRUE, showWarnings = FALSE)
snapshot <- file.path(cache_dir, "flora.csv")
revision <- "588c531d6e33d63cdef899d2605bd244cdf104f8"
if (!file.exists(snapshot)) {
  endpoint <- paste0(
    "repos/forrtproject/flora-validation/contents/output/flora.csv?ref=",
    revision
  )
  stopifnot(
    system2(
      "gh",
      c(
        "api",
        "-H",
        shQuote("Accept: application/vnd.github.raw+json"),
        shQuote(endpoint)
      ),
      stdout = snapshot
    ) ==
      0L
  )
}
stopifnot(
  digest::digest(file = snapshot, algo = "sha256") ==
    "34e1b29e43abcf5a9b065e2b4d121824d83020631b15c9a9af305ee02fce4057"
)
old <- read_source(file.path(baseline, "flora_candidates.csv"))
full <- read_source(snapshot)
pairs <- full[intersect(names(full), names(old))]
check_keys(pairs, "id")
pairs$original_in_i4r <- normalize_doi(pairs$doi_o) %in%
  read_source(file.path(i4r_dir, "articles.csv"))$doi
write_table(pairs, file.path(source_dir, "flora_candidates.csv"))
path <- file.path(source_dir, "metadata.csv")
if (!file.exists(path)) {
  stopifnot(file.copy(file.path(baseline, "metadata.csv"), path))
}
if ("--fetch" %in% commandArgs(trailingOnly = TRUE)) {
  budget <- start_budget(file.path(source_dir, "cost.json"), 0.50)
  collect_metadata(budget, TRUE)
  settle_budget(budget)
  repair_metadata(path)
}
