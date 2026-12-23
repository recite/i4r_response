macros <- new.env(parent = emptyenv())
macros$lines <- character()
add <- function(name, value) {
  macros$lines <- c(macros$lines, sprintf("\\newcommand{\\%s}{%s}", name, value))
}
integer_text <- function(x) format(x, big.mark = ",", scientific = FALSE, trim = TRUE)
number_text <- function(x) sprintf("\\ensuremath{%+.2f}", x)
interval_text <- function(lower, upper) sprintf("\\ensuremath{[%.2f,\\,%.2f]}", lower, upper)
add_window_estimates <- function(main, descriptive) {
  for (window in c("five_year", "short")) {
    prefix <- if (window == "five_year") "Main" else "Short"
    for (outcome in c("successful", "failed", "failed_minus_successful")) {
      suffix <- switch(
        outcome,
        successful = "Successful",
        failed = "Failed",
        failed_minus_successful = "Difference"
      )
      row <- main[main$window == window & main$outcome == outcome, ]
      stopifnot(nrow(row) == 1L)
      name <- paste0(prefix, suffix)
      add(paste0(name, "N"), row$originals)
      add(paste0(name, "Estimate"), number_text(row$estimate))
      add(paste0(name, "Interval"), interval_text(row$lower, row$upper))
    }
  }
  for (outcome in c("successful", "failed")) {
    prefix <- if (outcome == "successful") "Successful" else "Failed"
    row <- descriptive[descriptive$outcome == outcome, ]
    add(paste0(prefix, "Pre"), sprintf("%.1f", row$mean_target_pre))
    add(paste0(prefix, "ControlPre"), sprintf("%.1f", row$mean_control_pre))
    add(paste0(prefix, "PlaceboN"), row$placebo_originals)
    add(paste0(prefix, "Placebo"), number_text(row$mean_placebo_change))
  }
}
add_timing_checks <- function(timing, primary) {
  review <- timing$review
  agreement <- subset(timing$agreement, outcome == "failed_minus_successful")
  add("EarlierIndex", length(unique(review$article_id[review$flag == "earlier"])))
  add("UnknownIndex", length(unique(review$article_id[review$flag == "unknown"])))
  add("AgreeIndex", agreement$originals)
  add("AgreeEstimate", number_text(agreement$estimate))
  add("AgreeInterval", interval_text(agreement$lower, agreement$upper))
  pair <- timing$influential
  add(
    "PairShare",
    round(
      100 *
        sum(pair$difference_in_changes) /
        sum(primary$difference_in_changes[primary$outcome == "failed"])
    )
  )
  add(
    "WithoutPair",
    number_text(subset(timing$without_pair, outcome == "failed_minus_successful")$estimate)
  )
}
add_pool_checks <- function(trial) {
  before <- subset(trial, spec == "original")
  expanded <- subset(trial, spec == "expanded")
  stopifnot(identical(before$article_id, expanded$article_id))
  add("PilotN", nrow(before))
  add("PilotLevelOld", sprintf("%.2f", mean(abs(before$level_gap))))
  add("PilotLevelNew", sprintf("%.2f", mean(abs(expanded$level_gap))))
  add("PilotChangeOld", sprintf("%.2f", mean(abs(before$change_gap))))
  add("PilotChangeNew", sprintf("%.2f", mean(abs(expanded$change_gap))))
  add("PilotWins", sum(abs(expanded$change_gap) < abs(before$change_gap)))
}
write_macros <- function(prepared, matched, results, design, timing, trial, synthetic, attempts) {
  estimates <- results$estimates
  main <- estimates[estimates$specification == "all_eligible", ]
  events <- prepared$registry$events
  eligible <- events[events$status == "candidate_for_matching", ]
  primary <- matched$cases[matched$cases$window == "five_year", ]
  dependence <- results$dependence[results$dependence$window == "five_year", ]
  descriptive <- results$descriptive[results$descriptive$window == "five_year", ]
  add("RosterOriginals", integer_text(nrow(events)))
  add("EligibleOriginals", integer_text(nrow(eligible)))
  add("EligibleSuccessful", sum(eligible$outcome == "successful"))
  add("EligibleFailed", sum(eligible$outcome == "failed"))
  add("OutsideSupport", sum(primary$is_outside_support))
  add("OutsidePercent", sprintf("%.1f", 100 * mean(primary$is_outside_support)))
  add("ReportClusters", dependence$report_clusters)
  add("LargestReport", dependence$largest_report_originals)
  add("DistinctControls", dependence$distinct_controls)
  add("MaximumReuse", dependence$maximum_control_reuse)
  receipts <- prepared$inputs$citation_totals
  add("CompletedHistories", integer_text(sum(receipts$status == "complete")))
  add("RequestedHistories", integer_text(nrow(receipts)))
  add("CitationsThrough", last_citation_year)
  add("CommonHistoryN", length(design$common_originals))
  labels <- c("Three", "Five", "Eight", "Ten")
  years <- c(3, 5, 8, 10)
  for (i in seq_along(years)) {
    row <- design$coverage[design$coverage$matching_years == years[i], ]
    add(paste0(labels[i], "HistoryN"), row$available)
  }
  add("FirstEventYear", min(primary$event_year))
  add("LastEventYear", max(primary$event_year))
  add_window_estimates(main, descriptive)
  add_timing_checks(timing, primary)
  add_pool_checks(trial)
  contrast <- subset(synthetic$estimates, outcome == "failed_minus_successful")
  add("SyntheticContrast", number_text(contrast$estimate))
  add("SyntheticInterval", interval_text(contrast$lower, contrast$upper))
  dates <- subset(attempts$estimates, comparison == "Same two years" & period == "post")
  add("DateN", dates$papers)
  add("DateCells", dates$cells)
  add("DateContrast", number_text(dates$estimate))
  add("DateInterval", interval_text(dates$lower, dates$upper))
  add("JointN", attempts$joint_n)
  add("JointLargest", attempts$largest)
  add("JointClusters", attempts$joint_clusters)
  add("PairN", integer_text(attempts$pairs))
  writeLines(macros$lines, file.path(table_dir, "macros.tex"))
}

matched <- samples$peer_matches
results <- peers$results
design <- peers$design
prepared <- samples$peer_study
timing <- peers$timing
trial <- peers$pilot
synthetic <- peers$synthetic
attempts <- samples$peer_comparison
write_attempts(attempts)
write_macros(prepared, matched, results, design, timing, trial, synthetic, attempts)
write_validation(synthetic$diagnostics)
write_sensitivity(results$estimates)
write_diagnostics(subset(results$descriptive, window == "five_year"))
write_design_tables(design)

result <- growth$study
estimates <- result$estimates
papers <- result$papers
reports <- result$reports


write_attempts(result, "expanded")
primary <- subset(estimates, comparison == "Same two years" & period == "post")
omit <- subset(estimates, comparison == "Years, omit largest" & period == "post")
gap <- growth$followup$main[1, ]
stopifnot(abs(gap$beta - primary$estimate) < 1e-8)
values <- c(
  FailedBefore = sprintf("%.2f", gap$failed_before),
  FailedAfter = sprintf("%.2f", gap$failed_after),
  PassedBefore = sprintf("%.2f", gap$passed_before),
  PassedAfter = sprintf("%.2f", gap$passed_after),
  GrowthGap = sprintf("%.2f", abs(gap$beta)),
  GapPercent = sprintf("%.1f", abs(gap$percent)),
  GrowthDirection = if (gap$beta < 0) "less" else "more",
  ExpandedN = nrow(papers),
  ExpandedOverlap = primary$papers,
  ExpandedClusters = primary$reports,
  AdjustedLower = signed_value(result$cr2$CI_L),
  AdjustedUpper = signed_value(result$cr2$CI_U),
  AdjustedDf = sprintf("%.1f", result$cr2$df),
  AdjustedSE = sprintf("%.2f", result$cr2$SE),
  Entered = nrow(result$entered),
  Exited = nrow(result$exited),
  NewDOI = sum(result$entered$new_doi),
  ExpandedEstimate = signed_value(primary$estimate),
  ExpandedOmit = signed_value(omit$estimate),
  ExpandedLower = signed_value(primary$lower),
  ExpandedUpper = signed_value(primary$upper),
  MixedReports = nrow(reports),
  MixedPapers = sum(reports$failures + reports$successes),
  ReportShare = round(max(reports$weight) * 100),
  WithinReport = signed_value(sum(reports$weight * reports$post)),
  BeforeReport = signed_value(sum(reports$weight * reports$pre))
)
writeLines(
  sprintf("\\newcommand{\\%s}{%s}", names(values), values),
  file.path(table_dir, "expansion.tex")
)
