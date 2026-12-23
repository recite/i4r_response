cohort <- samples$cohort
papers <- cohort$papers
citation_history <- cohort$history
growth_estimates <- estimate_growth_by_comparison(papers)

# A paper with the same report year and outcome must have the same citation change in both rosters.
peer_papers <- samples$peer_comparison$papers
shared_papers <- papers |>
  dplyr::inner_join(
    peer_papers,
    by = c("article_id", "event_year", "outcome"),
    suffix = c("_study", "_peer"),
    relationship = "one-to-one"
  )
stopifnot(all(abs(shared_papers$post_study - shared_papers$post_peer) < 1e-8))

growth_study <- list(
  registry = cohort$registry,
  papers = papers,
  estimates = growth_estimates,
  reports = compare_within_reports(papers, cohort$registry$registry$links),
  entered = dplyr::anti_join(papers, peer_papers, by = "article_id"),
  exited = dplyr::anti_join(peer_papers, papers, by = "article_id")
)

# Within each five-year comparison, hold the papers fixed across follow-up windows.
matched_papers <- select_comparable_papers(papers, omit_largest = FALSE)
# A few large reports can carry much of the comparison. Check the interval
# with a leverage correction and Satterthwaite degrees of freedom.
year_model <- stats::lm(
  post ~ failed + interaction(event_year, indexed_year, drop = TRUE),
  data = matched_papers
)
growth_study$cr2 <- clubSandwich::conf_int(
  year_model,
  vcov = "CR2",
  cluster = matched_papers$report_cluster,
  coefs = "failed",
  test = "Satterthwaite"
) |>
  as.data.frame()

main_estimates <- estimate_followup_gaps(
  matched_papers,
  citation_history,
  windows = list(1:3, 4:5, 1:5)
)
smaller_projects <- select_comparable_papers(papers, omit_largest = TRUE)
sensitivity_estimates <- estimate_followup_gaps(
  smaller_projects,
  citation_history,
  windows = list(1:3, 1, 2, 3, 4, 5, 4:5, 1:5)
)
journal_estimates <- estimate_growth_gap(
  papers,
  c("indexed_year", "event_year", "journal_id"),
  "Same journal and years"
)

three_year_gaps <- growth_estimates |>
  dplyr::filter(period == "post", comparison %in% c("Same two years", "Years, omit largest"))
stopifnot(
  nrow(three_year_gaps) == 2L,
  abs(growth_study$cr2$beta - three_year_gaps$estimate[1]) < 1e-8,
  abs(main_estimates$beta[1] - three_year_gaps$estimate[1]) < 1e-8,
  abs(sensitivity_estimates$beta[1] - three_year_gaps$estimate[2]) < 1e-8
)
followup_estimates <- list(
  main = main_estimates,
  journal = journal_estimates,
  gaps = sensitivity_estimates
)
list(study = growth_study, followup = followup_estimates)
