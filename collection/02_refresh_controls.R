source("collection/setup.R")

pilot <- isTRUE(getOption("pilot_controls"))
if (pilot) {
  pending <- read_source(project_file("data", "pilot", "extra.csv"))
  pending$work_ids <- pending$openalex_id
} else {
  receipts <- read_source(file.path(source_dir, "citation_totals.csv"))
  elig <- readRDS(analysis_path)$peer_matches$eligibility
  members <- read_source(file.path(source_dir, "comparison_members.csv"))
  eligible <- elig[elig$status == "incomplete_baseline_histories", ]
  priority <- match(eligible$window, c("five_year", "three_year", "short"))
  pool_order <- unique(eligible$pool_id[order(priority)])
  pending <- receipts[receipts$status == "unavailable", ]
  ids <- unique(members$article_id[order(
    match(members$pool_id, pool_order),
    na.last = TRUE
  )])
  pending <- pending[
    match(intersect(ids, pending$article_id), pending$article_id),
  ]
}
folder <- file.path(cache_dir, "citations")
dir.create(folder, recursive = TRUE, showWarnings = FALSE)
urls <- vapply(
  pending$work_ids,
  function(id) {
    api_url(
      "works",
      filter = paste0(
        "cites:",
        id,
        ",type:article|review,to_publication_date:",
        last_citation_year,
        "-12-31"
      ),
      group_by = "publication_year",
      per_page = 200
    )
  },
  character(1),
  USE.NAMES = FALSE
)
paths <- file.path(
  folder,
  paste0(
    vapply(
      urls,
      digest::digest,
      character(1),
      algo = "sha256",
      serialize = FALSE,
      USE.NAMES = FALSE
    ),
    ".json"
  )
)
todo <- which(!file.exists(paste0(paths, ".source.json")))
message(length(todo), " relevant pending histories")
stopifnot(!anyDuplicated(paths))
limit <- getOption("history_limit", NA_integer_)
if (is.na(limit)) {
  limit <- length(todo)
}
todo <- head(todo, limit)
cap <- getOption("history_cap", 0)
stopifnot(cap >= 0, cap <= 10)
budget <- start_budget(file.path(cache_dir, "collection_cost.json"), cap)
for (batch in split(todo, ceiling(seq_along(todo) / 24))) {
  if (budget$requests >= 96L) {
    settle_budget(budget)
  }
  if (
    budget$free +
      budget$limit -
      budget$paid -
      budget$pending -
      budget$unreconciled <
      length(batch) * 0.0001
  ) {
    break
  }
  begin <- Sys.time()
  reqs <- lapply(urls[batch], function(url) {
    reserve_request(budget, 0.0001)
    httr2::request(url) |>
      httr2::req_user_agent("i4r-response-research/0.2") |>
      httr2::req_auth_bearer_token(openalex_key()) |>
      httr2::req_timeout(20) |>
      httr2::req_throttle(rate = 24, fill_time_s = 1)
  })
  responses <- httr2::req_perform_parallel(
    reqs,
    max_active = 16,
    on_error = "return",
    progress = FALSE
  )
  failures <- 0L
  for (i in seq_along(batch)) {
    if (
      !inherits(responses[[i]], "httr2_response") ||
        httr2::resp_status(responses[[i]]) != 200L
    ) {
      failures <- failures + 1L
      next
    }
    j <- batch[i]
    raw <- httr2::resp_body_raw(responses[[i]])
    parse_year_counts(jsonlite::fromJSON(
      rawToChar(raw),
      simplifyVector = FALSE
    ))
    writeBin(raw, paths[j])
    write_json_atomic(
      list(
        url = urls[j],
        retrieved_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
        sha256 = digest::digest(raw, algo = "sha256", serialize = FALSE),
        bytes = length(raw)
      ),
      paste0(paths[j], ".source.json")
    )
  }
  message(max(batch), "/", length(paths), " failures in batch ", failures)
  if (failures > 2L) {
    break
  }
  Sys.sleep(max(
    0,
    1.02 - as.numeric(difftime(Sys.time(), begin, units = "secs"))
  ))
}
settle_budget(budget)
