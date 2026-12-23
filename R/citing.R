normalize_reference_text <- function(text) {
  text |>
    tolower() |>
    stringr::str_replace_all("[^[:alnum:]]+", " ") |>
    stringr::str_squish()
}

# A report can cover several originals. Keep one row per registry link.
join_report_metadata <- function(study) {
  report_links <- study$registry$registry$links
  reports <- read_source(project_file("data", "expansion", "metadata.csv")) |>
    dplyr::select(doi, report_id = openalex_id, report_title = publisher_title)

  report_links |>
    dplyr::left_join(
      reports,
      by = dplyr::join_by(replication_doi == doi),
      relationship = "many-to-one"
    )
}

get_report_ids <- function(study, reports = join_report_metadata(study)) {
  links <- reports |>
    dplyr::filter(is_selected, article_id %in% study$papers$article_id)
  report_ids <- links$report_id
  stopifnot(!anyNA(report_ids), setequal(links$article_id, study$papers$article_id))
  purrr::map(split(report_ids, links$article_id), unique)
}

# One review can cite several originals. Count the paper once in the headline,
# but keep each link for the comparison that weights originals equally.
count_cocitations <- function(snapshot, originals, years) {
  report_ids <- snapshot$reports[originals$article_id]
  has_report <- purrr::map_lgl(report_ids, \(ids) length(ids) > 0L && all(nzchar(ids)))
  eligible_ids <- originals$article_id[has_report]
  report_years <- originals |>
    dplyr::filter(article_id %in% eligible_ids) |>
    dplyr::select(article_id, event_year)
  citations <- snapshot$pairs |>
    dplyr::inner_join(report_years, by = "article_id", relationship = "many-to-one") |>
    dplyr::filter((year - event_year) %in% years)
  cites_report <- lengths(citations$reports) > 0L
  shares_by_original <- tapply(cites_report, citations$article_id, mean)

  tibble::tibble(
    originals = length(eligible_ids),
    cited = length(shares_by_original),
    both = sum(shares_by_original > 0),
    papers = dplyr::n_distinct(citations$citing),
    joint = dplyr::n_distinct(citations$citing[cites_report]),
    percent = 100 * joint / papers,
    authors = dplyr::n_distinct(unlist(citations$authors)),
    joint_authors = dplyr::n_distinct(unlist(citations$authors[cites_report])),
    pairs = nrow(citations),
    joint_pairs = sum(cites_report),
    mean_share = 100 * mean(shares_by_original),
    median_share = 100 * median(shares_by_original)
  )
}

select_failure_citations <- function(study, snapshot) {
  failures <- study$papers |>
    dplyr::filter(failed == 1) |>
    dplyr::select(article_id, event_year, original = doi)

  snapshot$pairs |>
    dplyr::inner_join(failures, by = "article_id", relationship = "many-to-one") |>
    dplyr::filter((year - event_year) %in% 1:3) |>
    dplyr::mutate(doi = normalize_doi(doi), hit = lengths(reports) > 0L)
}

sample_citations <- function(citations) {
  eligible <- citations |>
    dplyr::filter(!is.na(doi), nzchar(doi)) |>
    dplyr::arrange(article_id, citing)
  set.seed(20261222)
  eligible[sample.int(nrow(eligible), 2000), ]
}

# Give each substitute original one vote, even when several share a report.
compute_placebo_rates <- function(references, substitute_reports) {
  if (!length(substitute_reports)) {
    return(rep(NA_real_, length(references)))
  }
  candidate_ids <- unique(unlist(substitute_reports))
  purrr::map_dbl(references, function(cited_ids) {
    if (!any(cited_ids %in% candidate_ids)) {
      return(0)
    }
    mean(purrr::map_lgl(substitute_reports, \(ids) any(ids %in% cited_ids)))
  })
}

# Only reports published by the citing year can qualify under the broader rule.
check_report_matches <- function(citations, failures, snapshot, report_links) {
  links <- report_links |>
    dplyr::filter(!is.na(report_id), nzchar(report_id))

  single_reports <- links |>
    dplyr::distinct(article_id, report_id) |>
    dplyr::count(report_id) |>
    dplyr::filter(n == 1L) |>
    dplyr::pull(report_id)
  failed_reports <- links |>
    dplyr::filter(source_outcome == "failed", publisher_type == "journal-article") |>
    dplyr::mutate(report_year = as.integer(substr(publisher_date, 1, 4)))
  reports_by_original <- split(failed_reports, failed_reports$article_id)
  journal_by_id <- stats::setNames(failures$journal_id, failures$article_id)
  originals_by_year <- split(failures$article_id, failures$event_year)

  split(citations, citations$article_id) |>
    purrr::map(function(links) {
      original_id <- links$article_id[1]
      same_year <- originals_by_year[[as.character(links$event_year[1])]]
      substitutes <- purrr::discard(snapshot$reports[same_year], \(ids) {
        any(ids %in% snapshot$reports[[original_id]])
      })
      journal_id <- journal_by_id[[original_id]]
      same_journal <- failures$article_id[failures$journal_id == journal_id]
      reports <- reports_by_original[[original_id]]

      links$strict <- purrr::map_lgl(links$reports, \(ids) any(ids %in% single_reports))
      links$broad <- links$hit |
        purrr::map2_lgl(links$report_refs, links$year, function(ids, year) {
          available <- which(reports$report_year <= year)
          any(ids %in% reports$report_id[available])
        })
      links$placebo <- compute_placebo_rates(links$report_refs, substitutes)
      links$journal_placebo <- compute_placebo_rates(
        links$report_refs,
        substitutes[names(substitutes) %in% same_journal]
      )
      links
    }) |>
    purrr::list_rbind()
}

# Keep coverage of the original separate from evidence of a joint citation.
verify_crossref_citations <- function(citations, report_links, records) {
  links <- report_links |>
    dplyr::filter(is_selected)
  report_dois <- split(links$replication_doi, links$article_id)
  report_titles <- split(normalize_reference_text(links$report_title), links$article_id)

  # Several sampled links can point to the same citing paper. Keep misses.
  sampled_links <- sample_citations(citations)
  references_by_doi <- records |>
    dplyr::transmute(doi, refs, matched_titles, found = TRUE)
  draw <- sampled_links |>
    dplyr::left_join(references_by_doi, by = "doi", relationship = "many-to-one")
  references <- draw$refs
  matched_titles <- draw$matched_titles

  tibble::tibble(
    article_id = draw$article_id,
    citing_doi = draw$doi,
    openalex = draw$hit,
    found = dplyr::coalesce(draw$found, FALSE),
    has_dois = lengths(references) > 0L,
    original = purrr::map2_lgl(draw$original, references, \(doi, refs) doi %in% refs),
    title = purrr::map2_lgl(matched_titles, article_id, \(titles, id) {
      any(report_titles[[id]] %in% titles)
    }),
    report = purrr::map2_lgl(references, article_id, \(refs, id) any(report_dois[[id]] %in% refs))
  )
}
