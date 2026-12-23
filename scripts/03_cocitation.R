study <- growth$study
snapshot <- readRDS(project_file("data", "expansion", "citing.rds"))
report_links <- join_report_metadata(study)
stopifnot(identical(snapshot$reports, get_report_ids(study, report_links)))
failed <- subset(study$papers, failed == 1)
stopifnot(all(nzchar(unlist(snapshot$reports[failed$article_id]))))
counts <- count_cocitations(snapshot, failed, 1:3)
failure_citations <- select_failure_citations(study, snapshot)
citation_links <- check_report_matches(failure_citations, failed, snapshot, report_links)
stopifnot(
  all(!citation_links$strict | citation_links$hit),
  all(!citation_links$hit | citation_links$broad),
  counts$joint == dplyr::n_distinct(citation_links$citing[citation_links$hit]),
  all(citation_links$placebo >= 0 & citation_links$placebo <= 1, na.rm = TRUE)
)
year_placebos <- subset(citation_links, !is.na(placebo))
journal_placebos <- subset(citation_links, !is.na(journal_placebo))
format_count <- function(x) format(x, big.mark = ",", trim = TRUE)
format_percent <- function(x) sprintf("%.1f", 100 * x)
format_cocitation_rate <- function(index) {
  format_percent(dplyr::n_distinct(citation_links$citing[index]) / counts$papers)
}
crossref_records <- readRDS(project_file("data", "expansion", "crossref_check.rds"))
audit <- verify_crossref_citations(citation_links, report_links, crossref_records)
verified_links <- subset(audit, original)
openalex_matches <- subset(verified_links, openalex)
openalex_nonmatches <- subset(verified_links, !openalex)
values <- c(
  AuditDraw = format_count(nrow(audit)),
  VerifiedLinks = format_count(nrow(verified_links)),
  AuditJoint = format_count(nrow(openalex_matches)),
  AuditOther = format_count(nrow(openalex_nonmatches)),
  ReportDOI = sum(openalex_matches$report),
  ReportEither = sum(openalex_matches$report | openalex_matches$title),
  ExtraReports = sum(openalex_nonmatches$report | openalex_nonmatches$title),
  FailedOriginals = counts$originals,
  CitedOriginals = counts$cited,
  CitingPapers = format_count(counts$papers),
  BothPapers = format_count(counts$joint),
  BothPercent = format_cocitation_rate(citation_links$hit),
  StrictPercent = format_cocitation_rate(citation_links$strict),
  BroadPercent = format_cocitation_rate(citation_links$broad),
  OriginalMean = sprintf("%.1f", counts$mean_share),
  OriginalMedian = sprintf("%.1f", counts$median_share),
  PlaceboPairs = format_count(nrow(year_placebos)),
  ActualRate = sprintf("%.2f", 100 * mean(year_placebos$hit)),
  PlaceboRate = sprintf("%.2f", 100 * mean(year_placebos$placebo)),
  JournalPairs = format_count(nrow(journal_placebos)),
  JournalActual = sprintf("%.2f", 100 * mean(journal_placebos$hit)),
  JournalPlacebo = sprintf("%.2f", 100 * mean(journal_placebos$journal_placebo)),
  RetrievalDate = paste(unique(format(snapshot$dates, "%B %d, %Y")), collapse = " to ")
)
writeLines(
  sprintf("\\newcommand{\\%s}{%s}", names(values), values),
  file.path(table_dir, "cocitation.tex")
)
cocitation <- list(counts = counts, pairs = citation_links, audit = audit)

papers <- study$papers
without_largest <- select_comparable_papers(papers, omit_largest = TRUE)
windows <- growth$followup

counts_by_group <- purrr::map(c("failed", "successful"), function(group) {
  group_papers <- dplyr::filter(papers, outcome == group)
  five_year_papers <- subset(group_papers, event_year + 5 <= last_citation_year)
  dplyr::bind_rows(
    count_cocitations(snapshot, group_papers, 1:3),
    count_cocitations(snapshot, subset(without_largest, outcome == group), 1:3),
    count_cocitations(snapshot, five_year_papers, 1:3),
    count_cocitations(snapshot, five_year_papers, 4:5),
    count_cocitations(snapshot, five_year_papers, 1:5)
  ) |>
    dplyr::mutate(
      outcome = group,
      sample = c("Full", "Comparison", rep("Five years", 3)),
      years = c("1–3", "1–3", "1–3", "4–5", "1–5"),
      .before = 1
    )
}) |>
  purrr::list_rbind()

list(
  cocitation = cocitation,
  followup = c(windows, list(counts = counts_by_group)),
  failure_citations = failure_citations
)
