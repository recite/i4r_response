matched <- samples$peer_matches
results <- peers$results
design <- peers$design
main <- subset(results$estimates, specification == "all_eligible")
outcome_labels <- c(
  successful = "Successful",
  failed = "Failed",
  failed_minus_successful = "Failed minus successful"
)
window_labels <- c(
  five_year = "Five-year matching history",
  three_year = "Three-year matching history",
  short = "Two before / one after"
)
plot_data <- main[main$window %in% c("five_year", "three_year"), ] |>
  dplyr::mutate(
    label = factor(
      outcome,
      levels = rev(names(outcome_labels)),
      labels = rev(unname(outcome_labels))
    ),
    window_label = factor(window, levels = names(window_labels), labels = unname(window_labels))
  )
figure <- ggplot2::ggplot(plot_data, ggplot2::aes(x = estimate, y = label)) +
  ggplot2::geom_vline(xintercept = 0, color = "grey60", linetype = "dashed", linewidth = 0.35) +
  ggplot2::geom_errorbar(ggplot2::aes(xmin = lower, xmax = upper), width = 0.1, orientation = "y") +
  ggplot2::geom_point(size = 2.4, color = accent) +
  ggplot2::facet_wrap(~window_label, nrow = 1) +
  ggplot2::labs(x = "Matched change in citations per paper per year", y = NULL) +
  theme_paper() +
  ggplot2::theme(panel.grid.major.y = ggplot2::element_blank())
save_figure("citation_response.pdf", figure, 2.6)

save_figure("replication_estimates.png", figure)

synthetic <- peers$synthetic
paths <- matched$paths |>
  dplyr::filter(window == "five_year") |>
  dplyr::left_join(
    synthetic$paths,
    by = c("article_id", "outcome", "event_time"),
    relationship = "one-to-one"
  ) |>
  dplyr::group_by(outcome, event_time) |>
  dplyr::summarise(
    Original = mean(target_citations),
    Nearest = mean(control_citations),
    Synthetic = mean(fitted_control),
    .groups = "drop"
  ) |>
  tidyr::pivot_longer(
    c("Original", "Nearest", "Synthetic"),
    names_to = "series",
    values_to = "citations"
  ) |>
  dplyr::mutate(
    outcome = factor(
      outcome,
      levels = c("successful", "failed"),
      labels = c("Successful replication", "Failed replication")
    ),
    series = factor(series, levels = c("Original", "Synthetic", "Nearest")),
    segment = interaction(series, event_time < 0)
  )
figure <- ggplot2::ggplot(
  paths,
  ggplot2::aes(x = event_time, y = citations, color = series, linetype = series)
) +
  ggplot2::geom_vline(xintercept = 0, color = "grey70", linewidth = 0.35) +
  ggplot2::geom_line(ggplot2::aes(group = segment), linewidth = 0.6) +
  ggplot2::geom_point(size = 1.5) +
  ggplot2::facet_wrap(~outcome, nrow = 1) +
  ggplot2::scale_color_manual(
    values = c(Original = "grey15", Nearest = "grey45", Synthetic = accent)
  ) +
  ggplot2::scale_linetype_manual(
    values = c(Original = "solid", Nearest = "dashed", Synthetic = "dotdash")
  ) +
  ggplot2::scale_x_continuous(breaks = -5:3) +
  ggplot2::scale_y_continuous(limits = c(0, NA)) +
  ggplot2::labs(
    x = "Years relative to report publication",
    y = "Citations per paper per year",
    color = NULL,
    linetype = NULL
  ) +
  theme_paper() +
  ggplot2::theme(
    strip.background = ggplot2::element_rect(fill = "#E8EFF2", color = NA),
    strip.text = ggplot2::element_text(size = 11, face = "bold", hjust = 0.5, color = "grey15"),
    panel.spacing.x = grid::unit(1.5, "lines"),
    panel.grid.major.x = ggplot2::element_blank(),
    legend.box.spacing = grid::unit(2, "pt")
  )
save_figure("citation_paths.pdf", figure, 2.9)
estimates <- design$estimates |>
  dplyr::filter(outcome == "failed_minus_successful") |>
  dplyr::mutate(
    matching_years = factor(
      matching_years,
      levels = c(10, 8, 5, 3),
      labels = c("Ten", "Eight", "Five", "Three")
    ),
    sample = factor(
      sample,
      levels = c("available", "common"),
      labels = c("Available papers", "Same papers at every length")
    )
  )
figure <- ggplot2::ggplot(estimates, ggplot2::aes(x = estimate, y = matching_years)) +
  ggplot2::geom_vline(xintercept = 0, linetype = "dashed", color = "grey60", linewidth = 0.35) +
  ggplot2::geom_errorbar(ggplot2::aes(xmin = lower, xmax = upper), orientation = "y", width = 0.1) +
  ggplot2::geom_point(color = accent, size = 2.4) +
  ggplot2::facet_wrap(~sample, nrow = 1) +
  ggplot2::labs(
    x = "Failed minus successful (citations per paper per year)",
    y = "Years used for matching"
  ) +
  theme_paper() +
  ggplot2::theme(panel.grid.major.y = ggplot2::element_blank())
save_figure("matching_history.pdf", figure, 2.5)
