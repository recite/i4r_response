# With two periods, differencing first removes each original's fixed level.
attempt_contrast <- function(papers, strata, label) {
  sample <- papers |>
    dplyr::group_by(dplyr::across(dplyr::all_of(strata))) |>
    dplyr::filter(dplyr::n_distinct(failed) == 2L) |>
    dplyr::mutate(cell = dplyr::cur_group_id()) |>
    dplyr::ungroup()
  reports <- dplyr::n_distinct(sample$report_cluster)
  purrr::map_dfr(c("pre", "post"), function(period) {
    sample$response <- sample[[period]]
    model <- fixest::feols(response ~ failed | cell, sample, vcov = ~report_cluster)
    bounds <- as.numeric(stats::confint(model)[1, ])
    tibble::tibble(
      comparison = label, period, papers = nrow(sample), cells = dplyr::n_distinct(sample$cell),
      reports, estimate = unname(stats::coef(model)["failed"]), lower = bounds[1], upper = bounds[2]
    )
  })
}

compare_attempts <- function(matched, inputs, events) {
  links <- matched$matches |>
    dplyr::filter(window == "five_year") |>
    dplyr::left_join(dplyr::select(events, article_id, journal_id, indexed_year, type), by = "article_id")
  donors <- inputs$comparison_articles[match(links$control_id, inputs$comparison_articles$article_id), ]
  stopifnot(
    all(donors$journal_id == links$journal_id), all(donors$indexed_publication_year == links$indexed_year),
    all(donors$type == links$type)
  )
  papers <- matched$paths |>
    dplyr::filter(window == "five_year") |>
    dplyr::group_by(article_id) |>
    dplyr::summarise(
      pre = mean(target_citations[event_time %in% -2:-1]) - mean(target_citations[event_time %in% -5:-4])
    ) |>
    dplyr::inner_join(dplyr::filter(matched$cases, window == "five_year"), by = "article_id") |>
    dplyr::left_join(dplyr::select(events, article_id, journal_id, indexed_year), by = "article_id") |>
    dplyr::mutate(all_papers = 1L, failed = as.integer(outcome == "failed"), post = target_post - target_pre)
  dates <- c("event_year", "indexed_year")
  joint <- papers |>
    dplyr::group_by(event_year, indexed_year, journal_id) |>
    dplyr::filter(dplyr::n_distinct(failed) == 2L) |>
    dplyr::ungroup()
  estimates <- dplyr::bind_rows(
    attempt_contrast(papers, "all_papers", "All attempts"),
    attempt_contrast(papers, "event_year", "Same report year"),
    attempt_contrast(papers, dates, "Same two years")
  )
  list(
    papers = papers, estimates = estimates, pairs = nrow(links), joint_n = nrow(joint),
    largest = max(table(joint$reports)), joint_clusters = dplyr::n_distinct(joint$report_cluster)
  )
}
