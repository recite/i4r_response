# With two periods, differencing first removes each original's fixed level.
estimate_growth_gap <- function(papers, strata, label) {
  comparable_papers <- papers |>
    dplyr::group_by(dplyr::across(dplyr::all_of(strata))) |>
    dplyr::filter(dplyr::n_distinct(failed) == 2L) |>
    dplyr::mutate(cell = dplyr::cur_group_id()) |>
    dplyr::ungroup()
  reports <- dplyr::n_distinct(comparable_papers$report_cluster)
  purrr::map(c("pre", "post"), function(period) {
    comparable_papers$response <- comparable_papers[[period]]
    model <- fixest::feols(response ~ failed | cell, comparable_papers, vcov = ~report_cluster)
    bounds <- as.numeric(stats::confint(model)[1, ])
    tibble::tibble(
      comparison = label,
      period,
      papers = nrow(comparable_papers),
      cells = dplyr::n_distinct(comparable_papers$cell),
      reports,
      estimate = unname(stats::coef(model)["failed"]),
      lower = bounds[1],
      upper = bounds[2]
    )
  }) |>
    purrr::list_rbind()
}

compare_attempts <- function(matched, inputs, events) {
  original_papers <- events |>
    dplyr::select(article_id, journal_id, indexed_year, type)
  peer_papers <- inputs$comparison_articles |>
    dplyr::select(
      control_id = article_id,
      peer_journal = journal_id,
      peer_year = indexed_publication_year,
      peer_type = type
    )
  five_year_matches <- matched$matches |>
    dplyr::filter(window == "five_year")

  links <- five_year_matches |>
    dplyr::left_join(original_papers, by = "article_id", relationship = "many-to-one") |>
    dplyr::left_join(peer_papers, by = "control_id", relationship = "many-to-one")
  stopifnot(
    all(links$journal_id == links$peer_journal),
    all(links$indexed_year == links$peer_year),
    all(links$type == links$peer_type)
  )

  five_year_cases <- matched$cases |>
    dplyr::filter(window == "five_year")
  publication_dates <- original_papers |>
    dplyr::select(-type)
  papers <- matched$paths |>
    dplyr::filter(window == "five_year") |>
    dplyr::group_by(article_id) |>
    dplyr::summarise(
      pre = mean(target_citations[event_time %in% -2:-1]) -
        mean(target_citations[event_time %in% -5:-4])
    ) |>
    dplyr::inner_join(
      five_year_cases,
      by = "article_id",
      relationship = "one-to-one",
      unmatched = "error"
    ) |>
    dplyr::left_join(publication_dates, by = "article_id", relationship = "one-to-one") |>
    dplyr::mutate(
      all_papers = 1L,
      failed = as.integer(outcome == "failed"),
      post = target_post - target_pre
    )
  dates <- c("event_year", "indexed_year")
  joint <- papers |>
    dplyr::group_by(event_year, indexed_year, journal_id) |>
    dplyr::filter(dplyr::n_distinct(failed) == 2L) |>
    dplyr::ungroup()
  estimates <- dplyr::bind_rows(
    estimate_growth_gap(papers, "all_papers", "All attempts"),
    estimate_growth_gap(papers, "event_year", "Same report year"),
    estimate_growth_gap(papers, dates, "Same two years")
  )
  list(
    papers = papers,
    estimates = estimates,
    pairs = nrow(links),
    joint_n = nrow(joint),
    largest = max(table(joint$reports)),
    joint_clusters = dplyr::n_distinct(joint$report_cluster)
  )
}

select_study_papers <- function(events, histories) {
  rows <- events |>
    dplyr::mutate(
      event_year = as.integer(event_year),
      all_papers = 1L,
      failed = as.integer(outcome == "failed"),
      original_year = as.integer(substr(original_publisher_date, 1, 4))
    ) |>
    dplyr::filter(original_year < event_year - 5, event_year + 3 <= last_citation_year)
  # The pretrend leaves a gap at year -3. The main contrast omits the report year.
  rows$pre <- mean_annual_citations(rows, histories, -2:-1) -
    mean_annual_citations(rows, histories, -5:-4)
  rows$post <- mean_annual_citations(rows, histories, 1:3) -
    mean_annual_citations(rows, histories, -3:-1)
  rows
}

estimate_growth_by_comparison <- function(papers) {
  dates <- c("event_year", "indexed_year")
  biggest <- names(sort(table(papers$report_cluster), decreasing = TRUE))[1]
  dplyr::bind_rows(
    estimate_growth_gap(papers, "all_papers", "All attempts"),
    estimate_growth_gap(papers, "event_year", "Same report year"),
    estimate_growth_gap(papers, dates, "Same two years"),
    estimate_growth_gap(subset(papers, report_cluster != biggest), dates, "Years, omit largest")
  )
}

compare_within_reports <- function(papers, links) {
  single_reports <- links |>
    dplyr::filter(is_selected) |>
    dplyr::distinct(article_id, replication_doi) |>
    dplyr::count(article_id) |>
    dplyr::filter(n == 1L)
  papers |>
    dplyr::semi_join(single_reports, by = "article_id") |>
    dplyr::group_by(reports) |>
    dplyr::filter(dplyr::n_distinct(failed) == 2L) |>
    dplyr::summarise(
      failures = sum(failed),
      successes = sum(1 - failed),
      weight = failures * successes / dplyr::n(),
      pre = mean(pre[failed == 1]) - mean(pre[failed == 0]),
      post = mean(post[failed == 1]) - mean(post[failed == 0])
    ) |>
    dplyr::mutate(weight = weight / sum(weight)) |>
    dplyr::arrange(dplyr::desc(weight))
}

select_comparable_papers <- function(papers, omit_largest) {
  largest <- names(which.max(table(papers$report_cluster)))
  papers |>
    dplyr::filter(!omit_largest | report_cluster != largest) |>
    dplyr::group_by(event_year, indexed_year) |>
    dplyr::filter(dplyr::n_distinct(failed) == 2L) |>
    dplyr::mutate(weight = abs(failed - mean(failed))) |>
    dplyr::ungroup()
}

# Year strata receive the same weights as in the fixed-effects regression.
# The percentage denominator is the observed pre-report rate among failures.
estimate_citation_gap <- function(papers, histories, years) {
  before <- mean_annual_citations(papers, histories, -3:-1)
  after <- mean_annual_citations(papers, histories, years)
  papers$post <- after - before
  model <- estimate_growth_gap(papers, c("event_year", "indexed_year"), "Same two years") |>
    dplyr::filter(period == "post")

  failed <- papers$failed == 1
  failed_before <- weighted.mean(before[failed], papers$weight[failed])
  failed_after <- weighted.mean(after[failed], papers$weight[failed])
  passed_before <- weighted.mean(before[!failed], papers$weight[!failed])
  passed_after <- weighted.mean(after[!failed], papers$weight[!failed])

  change_gap <- (failed_after - failed_before) - (passed_after - passed_before)
  stopifnot(abs(model$estimate - change_gap) < 1e-8, failed_before > 0)

  tibble::tibble(
    papers = nrow(papers),
    years = paste(unique(range(years)), collapse = "–"),
    failed_before,
    failed_after,
    passed_before,
    passed_after,
    beta = model$estimate,
    percent = 100 * beta / failed_before,
    low = 100 * model$lower / failed_before,
    high = 100 * model$upper / failed_before
  )
}

mean_annual_citations <- function(papers, histories, offsets) {
  rates <- purrr::map2_dbl(papers$article_id, papers$event_year, function(article_id, report_year) {
    years <- as.character(report_year + offsets)
    mean(histories[[article_id]][years])
  })
  stopifnot(all(is.finite(rates)))
  rates
}

estimate_followup_gaps <- function(papers, histories, windows) {
  five_year_papers <- dplyr::filter(papers, event_year + 5 <= last_citation_year)
  five_year_estimates <- windows |>
    purrr::map(\(years) estimate_citation_gap(five_year_papers, histories, years)) |>
    purrr::list_rbind()
  dplyr::bind_rows(estimate_citation_gap(papers, histories, 1:3), five_year_estimates)
}
