# Hold back the last two pre-report years to check prediction on unseen data.
validate_matches <- function(prepared, matched, windows) {
  histories <- make_history(prepared$inputs$citations)
  members <- split(
    prepared$inputs$comparison_members$article_id,
    prepared$inputs$comparison_members$pool_id
  )
  validation <- list()
  for (i in seq_len(nrow(matched$cases))) {
    case <- matched$cases[i, ]
    span <- windows[[case$window]]["before"]
    if (span < 5) {
      next
    }
    selected_pool <- matched$eligibility$pool_id[
      matched$eligibility$article_id == case$article_id & matched$eligibility$window == case$window
    ]
    donors <- select_eligible_donors(
      members[[selected_pool]],
      prepared$inputs,
      case$event_year - span
    )
    training <- seq.int(case$event_year - span, case$event_year - 3L)
    controls <- rank_controls(case$article_id, donors, histories, training)$control_id
    values <- compute_contrast(
      case$article_id,
      controls,
      histories,
      case$event_year - 2L,
      case$event_year - 1L
    )
    validation[[length(validation) + 1L]] <- tibble::tibble(
      article_id = case$article_id,
      outcome = case$outcome,
      matching_years = span,
      validation_change = values$difference_in_changes,
      validation_gap = mean(c(
        values$target_pre - values$control_pre,
        values$target_post - values$control_post
      ))
    )
  }
  dplyr::bind_rows(validation)
}

assess_design <- function(prepared) {
  windows <- list(
    three = c(before = 3L, after = 3L),
    five = c(before = 5L, after = 3L),
    eight = c(before = 8L, after = 3L),
    ten = c(before = 10L, after = 3L)
  )
  matched <- match_events(prepared$registry, prepared$inputs, windows, contrast_before = 3L)
  common <- Reduce(
    intersect,
    lapply(names(windows), function(window) {
      matched$cases$article_id[matched$cases$window == window]
    })
  )
  estimates <- list()
  for (window in names(windows)) {
    panel <- matched$changes[matched$changes$window == window, ]
    for (sample_type in c("available", "common")) {
      selected <- if (sample_type == "common") panel[panel$article_id %in% common, ] else panel
      estimates[[length(estimates) + 1L]] <- estimate_response(selected) |>
        dplyr::mutate(matching_years = windows[[window]]["before"], sample = sample_type)
    }
  }
  coverage <- matched$eligibility |>
    dplyr::group_by(window) |>
    dplyr::summarise(
      roster = dplyr::n(),
      old_enough = sum(!grepl("insufficient_full_baseline_age", status)),
      available = sum(status == "contrast_available"),
      baseline_uncollected = sum(status == "incomplete_baseline_histories"),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      matching_years = vapply(window, function(x) windows[[x]]["before"], numeric(1))
    ) |>
    dplyr::arrange(matching_years)
  list(
    coverage = coverage,
    estimates = dplyr::bind_rows(estimates),
    validation = validate_matches(prepared, matched, windows),
    cases = matched$cases,
    matches = matched$matches,
    common_originals = common
  )
}

matched <- samples$peer_matches
prepared <- samples$peer_study
results <- estimate_study(matched)

design <- assess_design(prepared)

# A disagreement flags a record for review. Neither date proves first disclosure.
selected_reports <- prepared$registry$links |>
  dplyr::filter(is_selected)
report_dates <- read_source(file.path(source_dir, "metadata.csv")) |>
  dplyr::select(doi, indexed_date)
panel <- matched$changes[matched$changes$window == "five_year", ]
cases <- dplyr::distinct(panel, article_id, event_year, outcome)

review <- selected_reports |>
  dplyr::inner_join(cases, by = "article_id", relationship = "many-to-one") |>
  dplyr::left_join(
    report_dates,
    by = dplyr::join_by(replication_doi == doi),
    relationship = "many-to-one"
  )
review$indexed_year <- parse_year(substr(review$indexed_date, 1, 4))
review$flag <- dplyr::case_when(
  is.na(review$indexed_year) ~ "unknown",
  review$indexed_year < review$event_year ~ "earlier",
  review$indexed_year == review$event_year ~ "same",
  TRUE ~ "later"
)
stopifnot(setequal(review$article_id, cases$article_id))
uncertain <- unique(review$article_id[review$flag != "same"])
stable <- estimate_response(panel[!panel$article_id %in% uncertain, ])
earlier <- unique(review$article_id[review$flag == "earlier"])
failed <- subset(matched$cases, window == "five_year" & outcome == "failed")
influential <- failed |>
  dplyr::filter(article_id %in% earlier) |>
  dplyr::slice_max(difference_in_changes, n = 2, with_ties = FALSE)
without_pair <- estimate_response(panel[!panel$article_id %in% influential$article_id, ])
timing <- list(
  review = review,
  agreement = stable,
  influential = influential,
  without_pair = without_pair
)

# Larger candidate pools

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
events <- matched$eligibility
cases <- events[
  events$window == "five_year" &
    events$status == "contrast_available" &
    events$pool_id %in% extra$pool_id,
]
histories <- make_history(dplyr::bind_rows(
  read_source(file.path(source_dir, "citations.csv")),
  counts
))
trial <- purrr::map(seq_len(nrow(cases)), function(i) {
  case <- cases[i, ]
  year <- as.integer(case$event_year)
  pool <- members$article_id[members$pool_id == case$pool_id]
  keep <- controls$article_id %in% pool & !controls$article_id %in% excluded$article_id
  original <- controls$article_id[keep & was_published_before(controls, year - 5L)]
  added <- extra$article_id[extra$pool_id == case$pool_id & was_published_before(extra, year - 5L)]
  stopifnot(
    length(original) == as.integer(case$eligible_controls),
    !case$article_id %in% c(original, added)
  )
  purrr::map(c("original", "expanded"), function(spec) {
    available <- if (spec == "original") original else c(original, added)
    selected <- rank_controls(case$article_id, available, histories, (year - 5L):(year - 3L))
    held <- compute_contrast(case$article_id, selected$control_id, histories, year - 2L, year - 1L)
    tibble::tibble(
      article_id = case$article_id,
      pool_id = case$pool_id,
      spec = spec,
      candidates = length(available),
      controls = paste(selected$control_id, collapse = "|"),
      level_gap = (held$target_pre + held$target_post - held$control_pre - held$control_post) / 2,
      change_gap = held$difference_in_changes
    )
  }) |>
    purrr::list_rbind()
}) |>
  purrr::list_rbind()
original_pool <- trial |>
  dplyr::filter(spec == "original")
reference <- design$validation |>
  dplyr::filter(matching_years == 5) |>
  dplyr::select(article_id, validation_change, validation_gap)
comparison <- original_pool |>
  dplyr::left_join(reference, by = "article_id", relationship = "one-to-one")
stopifnot(
  nrow(comparison) > 0L,
  all(abs(comparison$change_gap - comparison$validation_change) < 1e-8),
  all(abs(comparison$level_gap - comparison$validation_gap) < 1e-8)
)

# Synthetic controls

inputs <- prepared$inputs
histories <- make_history(inputs$citations)
members <- split(inputs$comparison_members$article_id, inputs$comparison_members$pool_id)
cases <- matched$cases |>
  dplyr::filter(window == "five_year") |>
  dplyr::left_join(
    matched$eligibility,
    by = c("article_id", "event_year", "window", "outcome"),
    relationship = "one-to-one"
  )
fits <- lapply(seq_len(nrow(cases)), function(i) {
  case <- cases[i, ]
  donors <- select_eligible_donors(members[[case$pool_id]], inputs, case$event_year - 5L)
  stopifnot(length(donors) == case$eligible_controls, !case$article_id %in% donors)
  fit_synthetic_control(case, donors, histories)
})
synthetic <- summarize_synthetic_controls(fits, design$validation)
list(results = results, design = design, timing = timing, pilot = trial, synthetic = synthetic)
