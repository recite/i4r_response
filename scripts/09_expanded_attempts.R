out <- project_file("data", "expansion")
registry <- expanded_registry(out)
events <- registry$eligible
extra <- read_source(file.path(out, "citations.csv"))
receipts <- read_source(file.path(out, "citation_totals.csv"))
validate_histories(extra, receipts)
reuse <- events$reuse
stopifnot(setequal(events$article_id[!reuse], receipts$article_id))
old <- read_source(file.path(source_dir, "citations.csv"))
history <- make_history(dplyr::bind_rows(old[old$article_id %in% events$article_id[reuse], ], extra))
papers <- direct_papers(events, history)
estimates <- direct_estimates(papers)
reports <- within_reports(papers)
previous <- readRDS(file.path(derived_dir, "attempts.rds"))$papers
retained <- dplyr::inner_join(papers, previous, by = c("article_id", "event_year", "outcome"))
stopifnot(all(abs(retained$post.x - retained$post.y) < 1e-8))
result <- list(
  registry = registry, papers = papers, estimates = estimates, reports = reports,
  entered = dplyr::anti_join(papers, previous, by = "article_id"),
  exited = dplyr::anti_join(previous, papers, by = "article_id")
)
saveRDS(result, file.path(derived_dir, "expanded.rds"))
write_attempts(result, "expanded")
primary <- subset(estimates, comparison == "Same two years" & period == "post")
omit <- subset(estimates, comparison == "Years, omit largest" & period == "post")
values <- c(
  ExpandedN = nrow(papers), ExpandedOverlap = primary$papers, Entered = nrow(result$entered),
  Exited = nrow(result$exited), NewDOI = sum(result$entered$new_doi),
  ExpandedEstimate = signed_value(primary$estimate), ExpandedOmit = signed_value(omit$estimate),
  ExpandedLower = signed_value(primary$lower), ExpandedUpper = signed_value(primary$upper),
  MixedReports = nrow(reports), MixedPapers = sum(reports$failures + reports$successes),
  ReportShare = round(max(reports$weight) * 100), WithinReport = signed_value(sum(reports$weight * reports$post)),
  BeforeReport = signed_value(sum(reports$weight * reports$pre))
)
writeLines(sprintf("\\newcommand{\\%s}{%s}", names(values), values), file.path(table_dir, "expansion.tex"))

summary <- sprintf(
  paste(
    "In the December registry, %d of %d replicated papers contribute to the comparison",
    "within the same indexed publication and report years. The failed-minus-successful",
    "difference in annual citation changes is **%+.2f** (95%% interval [%.2f, %.2f]).",
    "This sample overlaps the original registry."
  ), primary$papers, nrow(papers), primary$estimate, primary$lower, primary$upper
)
write_results(
  readRDS(file.path(derived_dir, "prepared_data.rds")),
  readRDS(file.path(derived_dir, "results.rds")), summary
)
