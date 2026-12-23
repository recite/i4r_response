# Lock a subset by journal/year hash before examining outcome trajectories.
source("R/config.R")
for (module in c("data", "api", "collection", "metadata")) source(file.path("R", paste0(module, ".R")))
out <- project_file("data", "pilot")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
elig <- readRDS(file.path(derived_dir, "matched_data.rds"))$eligibility
roster <- elig$pool_id[elig$window == "five_year" &
                         elig$status %in% c("incomplete_baseline_histories", "contrast_available")]
pools <- read_source(file.path(source_dir, "comparison_pools.csv"))
pools <- pools[pools$event_id %in% roster & as.integer(pools$pool_count) %in% 41:80, ]
pools <- head(pools[order(pools$event_id, method = "radix"), ], 12)
stopifnot(nrow(pools) == 12L)
write_table(pools, file.path(out, "pools.csv"))
fetch <- isTRUE(getOption("pilot_fetch"))
budget <- if (fetch) start_budget(file.path(cache_dir, "pool_cost.json")) else NULL
candidates <- lapply(seq_len(nrow(pools)), function(i) {
  pool <- pools[i, ]
  query <- api_url("works", filter = pool$query_filter, per_page = 100,
                   select = "id,doi,title,publication_year,publication_date,type,is_retracted,primary_location")
  if (fetch) Sys.sleep(1)
  response <- cached_json(query, "pilot", fetch, budget)
  works <- response$payload$results
  stopifnot(length(works) == response$payload$meta$count)
  records <- purrr::map_dfr(works, work_to_article)
  stopifnot(all(records$journal_id == pool$journal_id), all(records$indexed_publication_year == pool$year),
            all(records$type == pool$type), !anyDuplicated(records$openalex_id))
  records$pool_id <- pool$event_id
  records$source_sha256 <- response$receipt$sha256
  records
})
if (fetch) settle_budget(budget)
papers <- dplyr::bind_rows(candidates)
write_table(papers, file.path(out, "candidates.csv"))
metadata <- read_source(file.path(source_dir, "comparison_metadata.csv"))
missing <- setdiff(unique(papers$doi[nzchar(papers$doi)]), metadata$doi)
if (length(missing)) metadata <- upsert_records(metadata, lookup_crossref(missing, fetch), "doi")
metadata <- metadata[metadata$doi %in% papers$doi, ]
write_table(metadata, file.path(out, "metadata.csv"))
print(table(metadata$crossref_status))
