prepared <- readRDS(file.path(derived_dir, "prepared_data.rds"))
matched <- readRDS(file.path(derived_dir, "matched_data.rds"))
design <- readRDS(file.path(derived_dir, "design.rds"))
inputs <- prepared$inputs
histories <- make_history(inputs$citations)
members <- split(inputs$comparison_members$article_id, inputs$comparison_members$pool_id)
cases <- matched$cases |>
  dplyr::filter(window == "five_year") |>
  dplyr::left_join(matched$eligibility, by = c("article_id", "event_year", "window", "outcome"),
                   relationship = "one-to-one")
fits <- lapply(seq_len(nrow(cases)), function(i) {
  case <- cases[i, ]
  pool <- setdiff(members[[case$pool_id]], inputs$comparison_exclusions$article_id)
  rows <- inputs$comparison_articles[match(pool, inputs$comparison_articles$article_id), ]
  donors <- pool[published_before(rows, case$event_year - 5L)]
  stopifnot(length(donors) == case$eligible_controls, !case$article_id %in% donors)
  synthetic_case(case, donors, histories)
})
synthetic <- synthetic_results(fits, design$validation)
saveRDS(synthetic, file.path(derived_dir, "synthetic.rds"))
