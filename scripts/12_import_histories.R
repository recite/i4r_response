# Import complete responses offline so a failed build never repeats a download.
source("R/config.R")
for (module in c("data", "api", "collection")) source(file.path("R", paste0(module, ".R")))
receipts <- read_source(file.path(source_dir, "citation_totals.csv"))
annual <- read_source(file.path(source_dir, "citations.csv"))
pending <- receipts[receipts$status == "unavailable", ]
folder <- file.path(cache_dir, "citations")
files <- list.files(folder, pattern = "\\.source\\.json$", full.names = TRUE)
urls <- vapply(files, function(path) jsonlite::read_json(path)$url, character(1))
ids <- vapply(urls, function(url) {
  sub("^cites:([^,]+),.*", "\\1", httr2::url_parse(url)$query$filter)
}, character(1))
pending <- pending[pending$work_ids %in% ids, ]
message("Reading ", nrow(pending), " cached histories")
batches <- split(seq_len(nrow(pending)), ceiling(seq_len(nrow(pending)) / 500L))
parts <- lapply(batches, function(indices) {
  rows <- lapply(indices, function(i) acquire_history(pending[i, ], budget = NULL, fetch = FALSE))
  message("Validated through ", max(indices))
  list(
    annual = dplyr::bind_rows(lapply(rows, "[[", "annual")),
    receipts = dplyr::bind_rows(lapply(rows, "[[", "receipt"))
  )
})
if (length(parts)) {
  updated <- upsert_records(receipts, dplyr::bind_rows(lapply(parts, "[[", "receipts")), "article_id")
  counts <- upsert_records(annual, dplyr::bind_rows(lapply(parts, "[[", "annual")), c("article_id", "year"))
  stopifnot(nrow(updated) == nrow(receipts), sum(updated$status == "complete") ==
              sum(receipts$status == "complete") + nrow(pending))
  validate_histories(counts, updated)
  write_table(counts, file.path(source_dir, "citations.csv"))
  write_table(updated, file.path(source_dir, "citation_totals.csv"))
}
