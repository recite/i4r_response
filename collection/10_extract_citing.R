source("collection/setup.R")

read_citers <- function(paper, reports, cache, universe) {
  page <- 1L
  pages <- list()
  repeat {
    path <- file.path(cache, paste0(paper$article_id, "-", page, ".json.zlib"))
    raw <- readBin(path, "raw", file.size(path))
    data <- jsonlite::fromJSON(
      rawToChar(memDecompress(raw, "gzip")),
      simplifyVector = FALSE
    )
    if (page == 1L) {
      total <- data$meta$count
    }
    stopifnot(
      data$meta$count == total,
      data$meta$page == page,
      data$meta$per_page == 100
    )
    pages[[page]] <- data$results
    if (100 * page >= total) {
      break
    }
    page <- page + 1L
  }
  works <- do.call(c, pages)
  stopifnot(length(works) == total)
  if (!total) {
    return(NULL)
  }
  hits <- lapply(works, function(w) {
    refs <- unlist(w$referenced_works)
    stopifnot(paper$openalex_id %in% refs)
    intersect(refs, universe)
  })
  authors <- lapply(works, function(w) {
    ids <- unlist(lapply(w$authorships, function(a) a$author$id))
    setdiff(ids, c("", "https://openalex.org/A9999999999"))
  })
  tibble::tibble(
    article_id = paper$article_id,
    citing = vapply(works, "[[", "", "id"),
    doi = vapply(
      works,
      function(w) if (is.null(w$doi)) NA_character_ else w$doi,
      ""
    ),
    year = vapply(works, "[[", numeric(1), "publication_year"),
    reports = lapply(hits, intersect, reports),
    report_refs = hits,
    authors = authors
  )
}

study <- readRDS(analysis_path)$growth
reports <- get_report_ids(study)
papers <- study$papers
cache <- project_file("private-data", "citing")
metadata <- read_source(project_file("data", "expansion", "metadata.csv"))
links <- study$registry$registry$links
universe <- unique(metadata$openalex_id[
  metadata$doi %in% links$replication_doi
])
universe <- universe[nzchar(universe)]
pairs <- purrr::map(seq_len(nrow(papers)), function(i) {
  read_citers(papers[i, ], reports[[papers$article_id[i]]], cache, universe)
}) |>
  purrr::list_rbind()
check_keys(pairs, c("article_id", "citing"))
files <- list.files(cache, pattern = "[.]json[.]zlib$", full.names = TRUE)
dates <- range(as.Date(file.mtime(files), tz = "America/Los_Angeles"))
snapshot <- list(
  pairs = pairs,
  reports = reports,
  dates = dates,
  pages = length(files)
)
saveRDS(snapshot, project_file("data", "expansion", "citing.rds"))
