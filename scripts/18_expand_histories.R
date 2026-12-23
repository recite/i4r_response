source("R/config.R")
for (module in c("data", "api", "metadata", "events", "collection")) source(project_file("R", paste0(module, ".R")))
cache_dir <- project_file("private-data", "expansion")
out <- project_file("data", "expansion")
source("R/expansion.R")
events <- expanded_registry(out)$eligible
pending <- events[!events$reuse, ]
pending$role <- "original"
pending$work_ids <- pending$openalex_id
pending$indexed_publication_year <- pending$indexed_year
print(table(events$new_doi, events$reuse))
message(nrow(pending), " histories require retrieval")
fetch <- "--fetch" %in% commandArgs(trailingOnly = TRUE)
if (fetch || "--import" %in% commandArgs(trailingOnly = TRUE)) {
  budget <- if (fetch) start_budget(file.path(out, "cost.json"), 0.50) else NULL
  histories <- lapply(seq_len(nrow(pending)), function(i) acquire_history(pending[i, ], budget, fetch))
  if (fetch) settle_budget(budget)
  counts <- purrr::map_dfr(histories, "annual")
  totals <- purrr::map_dfr(histories, "receipt")
  validate_histories(counts, totals)
  write_table(counts, file.path(out, "citations.csv"))
  write_table(totals, file.path(out, "citation_totals.csv"))
}
