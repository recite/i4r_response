source("collection/setup.R")

reference_titles <- function(draw, study) {
  links <- subset(study$registry$registry$links, is_selected)
  meta <- read_source(project_file("data", "expansion", "metadata.csv"))
  links$title <- normalize_reference_text(meta$publisher_title[match(
    links$replication_doi,
    meta$doi
  )])
  originals <- normalize_reference_text(study$papers$title[match(
    links$article_id,
    study$papers$article_id
  )])
  # A replication can reuse a subtitle of the original. That text is ambiguous.
  ambiguous <- stringr::str_detect(originals, stringr::fixed(links$title))
  links$title[which(ambiguous)] <- NA_character_
  titles <- split(links$title, links$article_id)
  # Short, generic titles can match unrelated references.
  lapply(split(draw$article_id, draw$doi), function(ids) {
    x <- unique(unlist(titles[ids], use.names = FALSE))
    x[!is.na(x) & nchar(x) >= 40]
  })
}

match_titles <- function(work, expected) {
  if (!length(expected)) {
    return(character())
  }
  text <- unlist(lapply(work$reference, function(r) {
    c(r[["article-title"]], r$unstructured)
  }))
  text <- paste0(" ", normalize_reference_text(text), " ")
  expected[vapply(
    expected,
    function(x) any(grepl(paste0(" ", x, " "), text, fixed = TRUE)),
    logical(1)
  )]
}

cache_dir <- project_file("private-data", "citing")
study <- readRDS(analysis_path)$growth
snapshot <- readRDS(project_file("data", "expansion", "citing.rds"))
draw <- sample_citations(select_failure_citations(study, snapshot))
ids <- unique(draw$doi)
titles <- reference_titles(draw, study)
fetch <- "--fetch" %in% commandArgs(trailingOnly = TRUE)
lookup <- function(batch) {
  url <- httr2::request("https://api.crossref.org/works") |>
    httr2::req_url_query(
      filter = paste0("doi:", batch, collapse = ","),
      rows = 100,
      select = "DOI,reference"
    ) |>
    purrr::pluck("url")
  response <- cached_json(url, "validation", fetch)
  works <- response$payload$message$items
  if (length(works) != response$payload$message[["total-results"]]) {
    if (length(batch) == 1L) {
      stop("Truncated single DOI query")
    }
    return(
      purrr::map(split(batch, seq_along(batch) <= length(batch) / 2), lookup) |>
        purrr::list_rbind()
    )
  }
  purrr::map(works, function(work) {
    refs <- unlist(lapply(work$reference, function(r) r$DOI))
    tibble::tibble(
      doi = normalize_doi(work$DOI),
      refs = list(unique(tolower(trimws(refs)))),
      matched_titles = list(match_titles(
        work,
        titles[[normalize_doi(work$DOI)]]
      )),
      hash = response$receipt$sha256,
      retrieved = response$receipt$retrieved_at
    )
  }) |>
    purrr::list_rbind()
}
batches <- split(ids, ceiling(seq_along(ids) / 25))
results <- purrr::map(batches, function(batch) {
  if (fetch) {
    Sys.sleep(0.1)
  }
  lookup(batch)
}) |>
  purrr::list_rbind()
results <- subset(results, doi %in% ids)
check_keys(results, "doi")
saveRDS(results, project_file("data", "expansion", "crossref_check.rds"))
