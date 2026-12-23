join_report_publications <- function(pairs, metadata) {
  reports <- metadata |>
    dplyr::select(doi, publisher_date, publisher_journal, publisher_type, published_title_key = title_key)
  pairs |>
    dplyr::mutate(report_doi = normalize_doi(doi_r)) |>
    dplyr::left_join(reports, by = dplyr::join_by(report_doi == doi), relationship = "many-to-one")
}

select_first_report <- function(rows) {
  report_doi <- rows$report_doi
  dates <- rows$publisher_date
  journals <- rows$publisher_journal
  verified <- !is.na(dates) &
    nzchar(dates) &
    rows$publisher_type == "journal-article" &
    !startsWith(report_doi, "10.2139/") &
    !stringr::str_detect(tolower(journals), "ssrn")
  verified[is.na(verified)] <- FALSE
  empty <- list(
    event_year = NA_integer_,
    outcome = "",
    reports = "",
    selected_ids = "",
    chronology_status = "no_verified_report_publication",
    later_assessment_year = NA_integer_
  )
  if (!any(verified)) {
    return(empty)
  }
  years <- suppressWarnings(as.integer(substr(dates, 1, 4)))
  event_year <- min(years[verified])
  selected <- verified & years == event_year
  labels <- unique(rows$outcome[selected])
  source_years <- parse_year(rows$year_r)
  unresolved <- any(!verified & (is.na(source_years) | source_years <= event_year))
  later <- c(
    years[verified & years > event_year],
    source_years[!verified & source_years > event_year]
  )
  later <- later[!is.na(later)]
  list(
    event_year = event_year,
    outcome = if (length(labels) == 1L) labels else "mixed",
    reports = paste(sort(unique(report_doi[selected]), method = "radix"), collapse = ";"),
    selected_ids = paste(sort(rows$id[selected], method = "radix"), collapse = ";"),
    chronology_status = if (unresolved) {
      "earlier_or_same_year_unverified_report"
    } else {
      "earliest_recorded_journal_report_year"
    },
    later_assessment_year = if (length(later)) min(later) else NA_integer_
  )
}

# Keep all exclusion reasons so a reviewer can reconstruct the sample.
screen_event <- function(meta, event, rows, chosen, agrees, doi) {
  reasons <- character()
  if (meta$openalex_type != "article") {
    reasons <- c(reasons, "original_document_type_review_required")
  }
  if (event$chronology_status != "earliest_recorded_journal_report_year") {
    reasons <- c(reasons, event$chronology_status)
  }
  if (!event$outcome %in% c("successful", "failed")) {
    reasons <- c(reasons, "nonbinary_or_unresolved_outcome")
  }
  if (!nzchar(meta$openalex_id) || meta$publisher_type != "journal-article") {
    reasons <- c(reasons, "original_identity_or_journal_metadata_unavailable")
  }
  if (!nzchar(meta$journal_id) || !nzchar(meta$indexed_year)) {
    reasons <- c(reasons, "original_journal_year_missing")
  }
  if (meta$retracted != "False") {
    reasons <- c(reasons, "original_current_retraction_status_not_clear")
  }
  if (!nzchar(meta$title_key) || !all(rows$original_title_key == meta$title_key)) {
    reasons <- c(reasons, "original_title_review_required")
  }
  if (any(chosen & !agrees)) {
    reasons <- c(reasons, "report_title_review_required")
  }
  if (any(chosen & rows$report_doi == doi)) {
    reasons <- c(reasons, "original_equals_replication")
  }
  if (!is.na(event$event_year)) {
    if (
      !nzchar(meta$publisher_date) ||
        as.integer(substr(meta$publisher_date, 1, 4)) >= event$event_year - 2L
    ) {
      reasons <- c(reasons, "insufficient_full_baseline_age")
    }
    if (event$event_year + 1L > last_citation_year) {
      reasons <- c(reasons, "insufficient_complete_followup_years")
    }
  }
  reasons
}

build_events <- function(pairs, metadata) {
  check_keys(metadata, "doi")
  metadata$title_key <- normalize_title(metadata$publisher_title)
  pairs$original_doi <- normalize_doi(pairs$doi_o)
  pairs$original_title_key <- normalize_title(pairs$title_o)
  pairs$report_title_key <- normalize_title(pairs$title_r)
  replications <- pairs |>
    dplyr::filter(type == "replication", nzchar(original_doi)) |>
    join_report_publications(metadata)
  originals <- replications |>
    dplyr::distinct(doi = original_doi) |>
    dplyr::arrange(doi, .locale = "C") |>
    dplyr::left_join(metadata, by = "doi", relationship = "one-to-one") |>
    dplyr::mutate(dplyr::across(dplyr::everything(), ~ dplyr::coalesce(.x, "")))

  groups <- split(replications, replications$original_doi)
  other <- pairs[pairs$type != "replication" & nzchar(pairs$original_doi), ]
  results <- lapply(seq_len(nrow(originals)), function(i) {
    meta <- originals[i, ]
    doi <- meta$doi
    rows <- groups[[doi]]
    event <- select_first_report(rows)
    chosen <- rows$id %in% strsplit(event$selected_ids, ";", fixed = TRUE)[[1]]
    agrees <- nzchar(rows$report_title_key) & rows$report_title_key == rows$published_title_key
    agrees[is.na(agrees)] <- FALSE
    reasons <- screen_event(meta, event, rows, chosen, agrees, doi)
    earlier <- FALSE
    if (!is.na(event$event_year)) {
      other_years <- parse_year(other$year_r[other$original_doi == doi])
      earlier <- any(is.na(other_years) | other_years <= event$event_year)
    }
    record <- tibble::as_tibble(c(
      list(
        article_id = make_paper_id(doi),
        doi = doi,
        title = if (nzchar(meta$publisher_title)) meta$publisher_title else rows$title_o[1]
      ),
      event,
      list(
        original_publisher_date = meta$publisher_date,
        openalex_id = meta$openalex_id,
        indexed_year = meta$indexed_year,
        journal_id = meta$journal_id,
        journal = meta$journal,
        type = meta$openalex_type,
        retracted = meta$retracted,
        has_earlier_reproduction = earlier,
        has_i4r_overlap = any(parse_flag(rows$original_in_i4r)),
        status = if (length(reasons)) {
          paste(sort(unique(reasons), method = "radix"), collapse = ";")
        } else {
          "candidate_for_matching"
        }
      )
    ))
    links <- tibble::tibble(
      article_id = record$article_id,
      source_pair_id = rows$id,
      replication_doi = rows$doi_r,
      source_outcome = rows$outcome,
      source_year = rows$year_r,
      publisher_date = dplyr::coalesce(rows$publisher_date, ""),
      publisher_type = dplyr::coalesce(rows$publisher_type, ""),
      is_selected = chosen,
      is_title_match = agrees,
      source_collection = rows$source
    )
    list(event = record, links = links)
  })
  list(
    events = purrr::map(results, "event") |> purrr::list_rbind(),
    links = purrr::map(results, "links") |> purrr::list_rbind()
  )
}

# A paper links its selected reports into one cluster. Use the individual DOI
# fields because a semicolon can be part of a DOI as well as a list separator.
cluster_reports <- function(events, links) {
  edges <- links |>
    dplyr::filter(is_selected, article_id %in% events$article_id) |>
    dplyr::transmute(article_id, report_doi = normalize_doi(replication_doi)) |>
    dplyr::distinct()
  stopifnot(setequal(edges$article_id, events$article_id), all(nzchar(edges$report_doi)))

  graph <- igraph::graph_from_data_frame(edges, directed = FALSE)
  membership <- igraph::components(graph)$membership

  # The smallest DOI gives each component a stable label across input orderings.
  report_dois <- sort(unique(edges$report_doi), method = "radix")
  cluster_labels <- report_dois[!duplicated(membership[report_dois])]
  cluster_ids <- match(membership[events$article_id], membership[cluster_labels])
  stats::setNames(cluster_labels[cluster_ids], events$article_id)
}

build_replication_registry <- function(out) {
  pairs <- read_source(file.path(out, "flora_candidates.csv"))
  metadata <- read_source(file.path(out, "metadata.csv"))
  registry <- build_events(pairs, metadata)
  prior <- read_source(file.path(source_dir, "flora_candidates.csv"))
  old <- unique(normalize_doi(prior$doi_o[prior$type == "replication"]))
  registry$events$new_doi <- !registry$events$doi %in% old
  events <- subset(registry$events, status == "candidate_for_matching")
  events$report_cluster <- unname(cluster_reports(events, registry$links))
  stopifnot(!anyDuplicated(events$openalex_id))
  completed_histories <- read_source(file.path(source_dir, "citation_totals.csv")) |>
    dplyr::filter(status == "complete") |>
    dplyr::transmute(article_id, openalex_id = work_ids, reuse = TRUE)
  events <- events |>
    dplyr::left_join(
      completed_histories,
      by = c("article_id", "openalex_id"),
      relationship = "one-to-one"
    ) |>
    dplyr::mutate(reuse = dplyr::coalesce(reuse, FALSE))
  list(registry = registry, eligible = events)
}
