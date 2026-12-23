write_results <- function(prepared, results, update) {
  events <- prepared$registry$events
  eligible <- events[events$status == "candidate_for_matching", ]
  counts <- table(eligible$outcome)
  main <- results$estimates[results$estimates$specification == "all_eligible", ]
  primary <- main[main$window == "five_year" & main$outcome == "failed_minus_successful", ]
  short <- main[main$window == "short" & main$outcome == "failed_minus_successful", ]
  receipts <- prepared$inputs$citation_totals
  coverage <- sprintf(
    "We recovered complete citation histories for %s papers.",
    format(sum(receipts$status == "complete"), big.mark = ",")
  )
  lines <- c(
    "# Citation responses to replication assessments",
    "",
    update,
    "",
    sprintf(
      paste(
        "Five-year pre-report matching yields **%s originals**. The failed-minus-successful contrast",
        "is **%+.2f citations per paper per year**, with a 95%% interval of **[%.2f, %.2f]**."
      ),
      primary$originals,
      primary$estimate,
      primary$lower,
      primary$upper
    ),
    "",
    sprintf(
      paste(
        "The roster has %s originals eligible for matching: %s source-coded successful and %s",
        "failed replications. The shorter window has %s completed comparisons. The windows overlap;",
        "their sample sizes must not be added."
      ),
      nrow(eligible),
      counts["successful"],
      counts["failed"],
      short$originals
    ),
    "",
    knitr::kable(
      data.frame(
        Window = unname(c(
          five_year = "5 years (3 before, 3 after)",
          three_year = "3 years (3 before, 3 after)",
          short = "2 years (2 before, 1 after)"
        )[main$window]),
        Outcome = gsub("_", " ", main$outcome),
        Originals = main$originals,
        Change = sprintf("%+.2f", main$estimate),
        Interval = sprintf("[%.2f, %.2f]", main$lower, main$upper)
      ),
      format = "pipe",
      align = "llrrr",
      col.names = c("Match", "Outcome", "Papers", "Citations per year", "95% interval")
    )
  )
  support <- results$descriptive[results$descriptive$window == "five_year", ]
  lines <- c(
    lines,
    "",
    "![Matched citation changes and uncertainty](../figs/replication_estimates.png)",
    "",
    sprintf(
      paste(
        "%s Of the %s originals matched on five years, %s lie outside their sampled comparison pool's",
        "baseline citation range. Held-out pre-period changes also differ from zero. These",
        "diagnostics weaken a causal interpretation."
      ),
      coverage,
      primary$originals,
      sum(support$outside_support)
    ),
    "",
    paste(
      "The event is the first recorded journal publication of a replication report, not verified",
      "first public disclosure. Source success criteria vary. Citation counts measure attention,",
      "not agreement. The difference between the two estimates is not the causal effect of",
      "failing rather than succeeding."
    ),
    "",
    paste(
      "The direct comparison clusters by report group. Matched intervals cluster by paper and report group.",
      "See [the design](study_design.md), [source data](../data/README.md), and [estimates and",
      "diagnostics](../tabs/)."
    )
  )
  writeLines(lines, project_file("docs", "results.md"))
  readme_path <- project_file("README.md")
  readme <- readLines(readme_path)
  begin <- match("<!-- results:start -->", readme)
  end <- match("<!-- results:end -->", readme)
  if (is.na(begin) || is.na(end) || begin >= end) {
    stop("README result markers are missing")
  }
  writeLines(
    c(readme[seq_len(begin)], "", update, "", readme[seq.int(end, length(readme))]),
    readme_path
  )
}

followup_table <- function(rows, labels) {
  knitr::kable(
    rows,
    format = "html",
    col.names = labels,
    digits = 2,
    format.args = list(big.mark = ",")
  ) |>
    kableExtra::kable_styling(full_width = FALSE, position = "left")
}

write_followup <- function(counts, gaps, citation_links, annual) {
  examples <- citation_links |>
    dplyr::filter(hit, !is.na(doi)) |>
    dplyr::distinct(article_id, .keep_all = TRUE) |>
    dplyr::slice_head(n = 6) |>
    dplyr::transmute(original, report_id = purrr::map_chr(reports, 1), citing = doi)
  report_dois <- read_source(project_file("data", "expansion", "metadata.csv")) |>
    dplyr::select(report_id = openalex_id, report = doi)
  source_rows <- examples |>
    dplyr::left_join(report_dois, by = "report_id", relationship = "many-to-one") |>
    dplyr::select(original, report, citing)
  stopifnot(!anyNA(source_rows))
  writeLines(
    c(
      '<!doctype html><meta charset="utf-8"><title>Citations after replication</title>',
      "<style>body{max-width:1100px;margin:3em auto;font:16px/1.45 system-ui;color:#222;padding:0 1em}",
      "table{border-collapse:collapse;font-variant-numeric:tabular-nums}td,th{padding:5px 9px}",
      "th{background:#e5efed}tr{border-bottom:1px solid #ddd}h2{color:#165550}</style>",
      "<h1>Citations after replication</h1>",
      "<p>Years start with the first complete calendar year after the report. Follow-up ends in 2025.</p>",
      "<h2>How often do citing papers also cite the report?</h2>",
      "<p>Each article or review counts once per row. Both means it also cited a matching report for at least one",
      "original it cited. The last column averages the percentages across originals with citations.</p>",
      followup_table(
        counts[c(
          "outcome",
          "sample",
          "years",
          "originals",
          "cited",
          "papers",
          "joint",
          "percent",
          "mean_share"
        )],
        c(
          "Outcome",
          "Sample",
          "Years",
          "Originals",
          "Cited",
          "Citing papers",
          "Both",
          "% both",
          "Mean per original (%)"
        )
      ),
      "<p>One successful original lacks an indexed report ID and is excluded. Five years keeps the same originals",
      "throughout. A shared reference list cannot establish whether a paper discussed the replication result.</p>",
      "<h2>How many authors appear on these papers?</h2>",
      "<p>Each OpenAlex author ID counts once per row. Some records lack IDs or have incomplete author lists.",
      "A byline cannot establish which author chose a reference.</p>",
      followup_table(
        counts[c("outcome", "sample", "years", "authors", "joint_authors")],
        c("Outcome", "Sample", "Years", "All author IDs", "On papers citing both")
      ),
      "<h2>How did annual citations change?</h2>",
      "<p>The comparison holds original publication and report years fixed.",
      "Before covers years −3 to −1. The gap subtracts the successful group’s change from the failed group’s change.",
      "The percentages divide the gap and its clustered 95% limits by the failed group’s observed prior rate.</p>",
      followup_table(
        annual,
        c(
          "Originals",
          "Years",
          "Fail before",
          "Fail after",
          "Pass before",
          "Pass after",
          "Gap",
          "Gap (%)",
          "Low (%)",
          "High (%)"
        )
      ),
      "<h2>Excluding the largest replication project</h2>",
      followup_table(
        gaps,
        c(
          "Originals",
          "Years",
          "Fail before",
          "Fail after",
          "Pass before",
          "Pass after",
          "Gap",
          "Gap (%)",
          "Low (%)",
          "High (%)"
        )
      ),
      "<h2>Examples of matching references</h2>",
      "<p>First six distinct failed originals with a co-citing DOI in years 1–3, in input order.</p>",
      followup_table(source_rows, c("Original DOI", "Report DOI", "Citing DOI"))
    ),
    project_file("build", "followup.html")
  )
}

study <- growth$study
counts <- citations$cocitation$counts
number <- function(x) format(x, big.mark = ",", trim = TRUE)

primary <- subset(study$estimates, comparison == "Same two years" & period == "post")
study_summary <- sprintf(
  paste(
    "Among **%d papers** grouped by original publication year and replication report year,",
    "annual citations rose after both failed and successful replications. The difference in growth",
    "was **%+.2f citations per paper per year** (failed minus successful, 95%% interval [%.2f, %.2f]).",
    "We compare the three full years before each report with the three full years after it.",
    "Of %s papers that cited an original in the three years after a failed replication,",
    "**%s (%s%%)** also cited the report."
  ),
  primary$papers,
  primary$estimate,
  primary$lower,
  primary$upper,
  number(counts$papers),
  number(counts$joint),
  sprintf("%.1f", counts$percent)
)
write_results(
  samples$peer_study,
  peers$results,
  study_summary
)

followup <- citations$followup
dir.create(project_file("build"), showWarnings = FALSE)
write_followup(followup$counts, followup$gaps, citations$failure_citations, followup$main)
