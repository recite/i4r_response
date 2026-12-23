source("collection/setup.R")

cache <- project_file("private-data", "citing")
dir.create(cache, recursive = TRUE, showWarnings = FALSE)
sample <- readRDS(analysis_path)$growth$papers
if (!"--all" %in% commandArgs(trailingOnly = TRUE)) {
  sample <- head(sample, 10)
}
account <- read_account()
stopifnot(account$endpoint_costs_usd$list == 0.0001)
ledger <- file.path(cache, "cost.json")
prior <- if (file.exists(ledger)) {
  jsonlite::read_json(ledger)$reserved_requests
} else {
  0L
}
pending <- tibble::tibble(
  id = sample$article_id,
  work = sample$openalex_id,
  year = sample$event_year,
  page = 1L
)
while (nrow(pending)) {
  batch <- head(pending, 8)
  pending <- pending[-seq_len(nrow(batch)), ]
  files <- file.path(cache, paste0(batch$id, "-", batch$page, ".json.zlib"))
  missing <- which(!file.exists(files))
  if (length(missing)) {
    prior <- prior + length(missing)
    stopifnot(prior <= 5000L)
    write_json_atomic(
      list(reserved_requests = prior, ceiling_usd = 0.50, list_cost = 0.0001),
      ledger
    )
    requests <- lapply(missing, function(i) {
      query <- paste0(
        "cites:",
        batch$work[i],
        ",type:article|review,publication_year:",
        batch$year[i] + 1L,
        "-",
        min(last_citation_year, batch$year[i] + 5L)
      )
      httr2::request("https://api.openalex.org/works") |>
        httr2::req_url_query(
          filter = query,
          per_page = 100,
          page = batch$page[i],
          select = "id,doi,publication_year,referenced_works,authorships"
        ) |>
        httr2::req_auth_bearer_token(openalex_key()) |>
        httr2::req_timeout(45)
    })
    responses <- httr2::req_perform_parallel(
      requests,
      max_active = 8,
      on_error = "return",
      progress = FALSE
    )
    for (j in seq_along(missing)) {
      response <- responses[[j]]
      if (
        !inherits(response, "httr2_response") ||
          httr2::resp_status(response) != 200
      ) {
        next
      }
      raw <- httr2::resp_body_raw(response)
      path <- files[missing[j]]
      writeBin(memCompress(raw, "gzip"), paste0(path, ".part"))
      stopifnot(file.rename(paste0(path, ".part"), path))
    }
    if (any(!file.exists(files))) stop("Incomplete batch, resume from cache")
  }
  for (i in seq_len(nrow(batch))) {
    obj <- jsonlite::fromJSON(
      rawToChar(memDecompress(
        readBin(files[i], "raw", file.size(files[i])),
        "gzip"
      )),
      simplifyVector = FALSE
    )
    stopifnot(obj$meta$per_page == 100, obj$meta$page == batch$page[i])
    if (obj$meta$count > batch$page[i] * 100) {
      pending <- dplyr::bind_rows(
        pending,
        dplyr::mutate(batch[i, ], page = page + 1L)
      )
    }
  }
  if (length(missing)) {
    message(prior, " requests reserved, ", nrow(pending), " pages queued")
  }
}
