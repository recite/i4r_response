paper_table <- function(data, name, headers, align, groups = NULL) {
  tab <- knitr::kable(
    data,
    format = "latex",
    booktabs = TRUE,
    linesep = "",
    col.names = headers,
    align = align,
    row.names = FALSE
  )
  if (!is.null(groups)) {
    stopifnot(sum(groups) == nrow(data))
    tab <- kableExtra::pack_rows(tab, index = groups, bold = FALSE, italic = TRUE)
  }
  writeLines(as.character(tab), file.path(table_dir, paste0(name, ".tex")))
}

signed_value <- function(x) {
  ifelse(round(x, 2) == 0, "0.00", chartr("-", "−", sprintf("%+.2f", x)))
}

write_sensitivity <- function(estimates) {
  samples <- c(
    all_eligible = "All comparisons",
    omit_largest_report = "Omit largest report",
    no_later_assessment = "No later recorded replication",
    no_prior_other_assessment = "Exclude reproduction or I4R flags",
    within_donor_pool_range = "Within candidate range"
  )
  windows <- c(five_year = "Five years", three_year = "Three years", short = "Two years")
  rows <- estimates |>
    dplyr::filter(outcome == "failed_minus_successful") |>
    dplyr::arrange(match(window, names(windows)), match(specification, names(samples))) |>
    dplyr::transmute(
      sample = unname(samples[specification]),
      originals,
      estimate = signed_value(estimate),
      interval = chartr("-", "−", sprintf("[%.2f, %.2f]", lower, upper))
    )
  groups <- stats::setNames(rep(length(samples), length(windows)), windows)
  paper_table(
    rows,
    "sensitivity",
    c("Matching history and sample", "Papers", "Difference", "95% interval"),
    "lrrr",
    groups
  )
}

write_diagnostics <- function(data) {
  labels <- c(
    originals = "Original papers",
    mean_target_pre = "Original citations before report",
    mean_target_post = "Original citations after report",
    mean_control_pre = "Control citations before report",
    mean_control_post = "Control citations after report",
    outside_support = "Outside candidate range (papers)",
    placebo_originals = "With earlier histories (papers)",
    mean_placebo_change = "Earlier difference in changes"
  )
  column <- function(group) {
    row <- data[data$outcome == group, ]
    vapply(
      names(labels),
      function(field) {
        count <- field %in% c("originals", "outside_support", "placebo_originals")
        sprintf(if (count) "%d" else "%.2f", row[[field]])
      },
      character(1)
    )
  }
  rows <- data.frame(
    quantity = labels,
    successful = column("successful"),
    failed = column("failed")
  )
  paper_table(rows, "diagnostics", c("Quantity", "Successful", "Failed"), "lrr")
}

write_design_tables <- function(design) {
  coverage <- design$coverage |>
    dplyr::select(matching_years, old_enough, available)
  paper_table(
    coverage,
    "design_coverage",
    c("Matching years", "Old enough", "Complete comparisons"),
    "rrr"
  )
  validation <- design$validation |>
    dplyr::group_by(matching_years, outcome) |>
    dplyr::summarise(
      originals = dplyr::n(),
      level = signed_value(mean(validation_gap)),
      change = signed_value(mean(validation_change)),
      .groups = "drop"
    ) |>
    dplyr::mutate(outcome = stringr::str_to_sentence(outcome))
  paper_table(
    validation,
    "design_validation",
    c("Years", "Outcome", "Papers", "Level gap", "Change gap"),
    "rlrrr"
  )
}

write_validation <- function(errors) {
  rows <- errors |>
    dplyr::mutate(
      outcome = stringr::str_to_sentence(outcome),
      dplyr::across(mean_gap:mean_growth, signed_value),
      dplyr::across(absolute_gap:absolute_growth, function(x) sprintf("%.2f", x))
    )
  tab <- knitr::kable(
    rows,
    format = "latex",
    booktabs = TRUE,
    linesep = "",
    align = "llrrrrr",
    col.names = c("Outcome", "Method", "Papers", "Level", "Growth", "Level", "Growth")
  ) |>
    kableExtra::add_header_above(c(" " = 3, "Mean gap" = 2, "Mean absolute error" = 2))
  writeLines(as.character(tab), file.path(table_dir, "synthetic.tex"))
}

write_attempts <- function(attempts, name = "attempts") {
  rows <- attempts$estimates |>
    dplyr::mutate(
      interval = chartr("-", "−", sprintf("[%.2f, %.2f]", lower, upper)),
      estimate = signed_value(estimate)
    ) |>
    dplyr::select(comparison, papers, period, estimate, interval) |>
    tidyr::pivot_wider(names_from = period, values_from = c(estimate, interval)) |>
    dplyr::select(comparison, papers, estimate_pre, interval_pre, estimate_post, interval_post)
  tab <- knitr::kable(
    rows,
    format = "latex",
    booktabs = TRUE,
    linesep = "",
    align = "lrrrrr",
    col.names = c("Comparison", "Papers", "Gap", "95% interval", "Gap", "95% interval")
  ) |>
    kableExtra::add_header_above(c(" " = 2, "Before the report" = 2, "Across the report" = 2))
  writeLines(as.character(tab), file.path(table_dir, paste0(name, ".tex")))
}
