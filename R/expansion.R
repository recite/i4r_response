# A Crossref filter can return an alias in place of the requested DOI.
# Split a conflicting batch so the other records still receive exact DOI checks.
resolve_batch <- function(ids) {
  rows <- lookup_crossref(ids, fetch = TRUE)
  if (!any(rows$detail == "Truncated or conflicting Crossref batch") || length(ids) == 1L) return(rows)
  halves <- split(ids, seq_along(ids) <= length(ids) / 2)
  purrr::map_dfr(halves, resolve_batch)
}

repair_metadata <- function(path) {
  records <- read_source(path)
  pending <- records$doi[records$detail == "Truncated or conflicting Crossref batch"]
  if (!length(pending)) return(invisible(NULL))
  found <- resolve_batch(pending)
  good <- subset(found, crossref_status == "complete")
  records[match(good$doi, records$doi), names(good)] <- good
  write_table(records, path)
  write_metadata_receipts()
}

direct_papers <- function(events, histories) {
  rows <- events |>
    dplyr::mutate(
      event_year = as.integer(event_year), all_papers = 1L, failed = as.integer(outcome == "failed"),
      original_year = as.integer(substr(original_publisher_date, 1, 4))
    ) |>
    dplyr::filter(original_year < event_year - 5, event_year + 3 <= last_citation_year)
  counts <- t(vapply(seq_len(nrow(rows)), function(i) {
    years <- rows$event_year[i] + c(-5:-1, 1:3)
    unname(histories[[rows$article_id[i]]][as.character(years)])
  }, numeric(8)))
  stopifnot(!anyNA(counts))
  rows$pre <- rowMeans(counts[, 4:5]) - rowMeans(counts[, 1:2])
  rows$post <- rowMeans(counts[, 6:8]) - rowMeans(counts[, 3:5])
  rows
}

direct_estimates <- function(papers) {
  dates <- c("event_year", "indexed_year")
  biggest <- names(sort(table(papers$report_cluster), decreasing = TRUE))[1]
  dplyr::bind_rows(
    attempt_contrast(papers, "all_papers", "All attempts"),
    attempt_contrast(papers, "event_year", "Same report year"),
    attempt_contrast(papers, dates, "Same two years"),
    attempt_contrast(subset(papers, report_cluster != biggest), dates, "Years, omit largest")
  )
}

within_reports <- function(papers) {
  papers |>
    dplyr::filter(!grepl(";", reports, fixed = TRUE)) |>
    dplyr::group_by(reports) |>
    dplyr::filter(dplyr::n_distinct(failed) == 2L) |>
    dplyr::summarise(
      failures = sum(failed), successes = sum(1 - failed), weight = failures * successes / dplyr::n(),
      pre = mean(pre[failed == 1]) - mean(pre[failed == 0]),
      post = mean(post[failed == 1]) - mean(post[failed == 0])
    ) |>
    dplyr::mutate(weight = weight / sum(weight)) |>
    dplyr::arrange(dplyr::desc(weight))
}

expanded_registry <- function(out) {
  pairs <- read_source(file.path(out, "flora_candidates.csv"))
  metadata <- read_source(file.path(out, "metadata.csv"))
  registry <- build_events(pairs, metadata)
  prior <- read_source(file.path(source_dir, "flora_candidates.csv"))
  old <- unique(normalize_doi(prior$doi_o[prior$type == "replication"]))
  registry$events$new_doi <- !registry$events$doi %in% old
  events <- subset(registry$events, status == "candidate_for_matching")
  events$report_cluster <- unname(connect_reports(events))
  stopifnot(!anyDuplicated(events$openalex_id))
  receipts <- read_source(file.path(source_dir, "citation_totals.csv"))
  index <- match(events$article_id, receipts$article_id)
  reuse <- !is.na(index) & receipts$work_ids[index] == events$openalex_id & receipts$status[index] == "complete"
  events$reuse <- reuse
  list(registry = registry, eligible = events)
}
