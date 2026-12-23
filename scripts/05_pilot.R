# Compare the same originals and fitting years under both candidate sets.
out <- project_file("data", "pilot")
extra <- read_source(file.path(out, "extra.csv"))
counts <- read_source(file.path(out, "citations.csv"))
receipt <- read_source(file.path(out, "receipts.csv"))
validate_histories(counts, receipt)
stopifnot(setequal(receipt$article_id, extra$article_id))
controls <- read_source(file.path(source_dir, "comparison_articles.csv"))
excluded <- read_source(file.path(source_dir, "comparison_exclusions.csv"))
members <- read_source(file.path(source_dir, "comparison_members.csv"))
events <- readRDS(file.path(derived_dir, "matched_data.rds"))$eligibility
cases <- events[events$window == "five_year" & events$status == "contrast_available" &
                  events$pool_id %in% extra$pool_id, ]
histories <- make_history(dplyr::bind_rows(read_source(file.path(source_dir, "citations.csv")), counts))
trial <- purrr::map_dfr(seq_len(nrow(cases)), function(i) {
  case <- cases[i, ]
  year <- as.integer(case$event_year)
  pool <- members$article_id[members$pool_id == case$pool_id]
  keep <- controls$article_id %in% pool & !controls$article_id %in% excluded$article_id
  original <- controls$article_id[keep & published_before(controls, year - 5L)]
  added <- extra$article_id[extra$pool_id == case$pool_id & published_before(extra, year - 5L)]
  stopifnot(length(original) == as.integer(case$eligible_controls), !case$article_id %in% c(original, added))
  purrr::map_dfr(c("original", "expanded"), function(spec) {
    available <- if (spec == "original") original else c(original, added)
    selected <- rank_controls(case$article_id, available, histories, (year - 5L):(year - 3L))
    held <- compute_contrast(case$article_id, selected$control_id, histories, year - 2L, year - 1L)
    tibble::tibble(
      article_id = case$article_id, pool_id = case$pool_id, spec = spec, candidates = length(available),
      controls = paste(selected$control_id, collapse = "|"),
      level_gap = (held$target_pre + held$target_post - held$control_pre - held$control_post) / 2,
      change_gap = held$difference_in_changes
    )
  })
})
before <- trial[trial$spec == "original", ]
reference <- readRDS(file.path(derived_dir, "design.rds"))$validation
reference <- reference[reference$matching_years == "5", ]
idx <- match(before$article_id, reference$article_id)
stopifnot(nrow(before) > 0L, !anyNA(idx),
          all(abs(before$change_gap - as.numeric(reference$validation_change[idx])) < 1e-8),
          all(abs(before$level_gap - as.numeric(reference$validation_gap[idx])) < 1e-8))
saveRDS(trial, file.path(derived_dir, "pilot.rds"))
