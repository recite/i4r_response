write_results <- function(prepared, results, update) {
  events <- prepared$registry$events
  eligible <- events[events$status == "candidate_for_matching", ]
  counts <- table(eligible$outcome)
  main <- results$estimates[results$estimates$specification == "all_eligible", ]
  primary <- main[main$window == "five_year" & main$outcome == "failed_minus_successful", ]
  short <- main[main$window == "short" & main$outcome == "failed_minus_successful", ]
  receipts <- prepared$inputs$citation_totals
  coverage <- sprintf("We recovered complete citation histories for %s papers.",
                      format(sum(receipts$status == "complete"), big.mark = ","))
  lines <- c(
    "# Citation responses to replication assessments", "", update, "",
    sprintf(
      paste(
        "Five-year pre-report matching yields **%s originals**. The failed-minus-successful contrast",
        "is **%+.2f citations per paper per year**, with a 95%% interval of **[%.2f, %.2f]**."
      ),
      primary$originals, primary$estimate, primary$lower, primary$upper
    ), "",
    sprintf(
      paste(
        "The roster has %s originals eligible for matching: %s source-coded successful and %s",
        "failed replications. The shorter window has %s completed comparisons. The windows overlap;",
        "their sample sizes must not be added."
      ),
      nrow(eligible), counts["successful"], counts["failed"], short$originals
    ), "",
    knitr::kable(
      data.frame(
        Window = unname(c(five_year = "5 years (3 before, 3 after)", three_year = "3 years (3 before, 3 after)",
                          short = "2 years (2 before, 1 after)")[main$window]),
        Outcome = gsub("_", " ", main$outcome), Originals = main$originals,
        Change = sprintf("%+.2f", main$estimate), Interval = sprintf("[%.2f, %.2f]", main$lower, main$upper)
      ), format = "pipe", align = "llrrr",
      col.names = c("Match", "Outcome", "Papers", "Citations per year", "95% interval")
    )
  )
  support <- results$descriptive[results$descriptive$window == "five_year", ]
  lines <- c(
    lines, "", "![Matched citation changes and uncertainty](../figs/replication_estimates.png)", "",
    sprintf(
      paste(
        "%s Of the %s originals matched on five years, %s lie outside their sampled comparison pool's",
        "baseline citation range. Held-out pre-period changes also differ from zero. These",
        "diagnostics weaken a causal interpretation."
      ),
      coverage, primary$originals, sum(support$outside_support)
    ), "",
    paste(
      "The event is the first recorded journal publication of a replication report, not verified",
      "first public disclosure. Source success criteria vary. Citation counts measure attention,",
      "not agreement. The difference between the two estimates is not the causal effect of",
      "failing rather than succeeding."
    ), "",
    paste(
      "Intervals use two-way paper/report clustering, conditional on matches and classifications.",
      "See [the design](study_design.md), [source data](../data/README.md), and [estimates and",
      "diagnostics](../tabs/)."
    )
  )
  writeLines(lines, project_file("docs", "results.md"))
  readme_path <- project_file("README.md")
  readme <- readLines(readme_path)
  begin <- match("<!-- results:start -->", readme)
  end <- match("<!-- results:end -->", readme)
  if (is.na(begin) || is.na(end) || begin >= end) stop("README result markers are missing")
  headline <- sprintf(paste(
    "Across **%s originals**, the matched change after failed replications was",
    "**%+.2f citations per paper per year** relative to successful replications",
    "(95%% interval [%.2f, %.2f]). Citation trends already differed before publication."
  ), primary$originals, primary$estimate, primary$lower, primary$upper)
  writeLines(c(readme[seq_len(begin)], "", update, "", headline,
               readme[seq.int(end, length(readme))]), readme_path)
}
