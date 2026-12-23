testthat::test_that("shared citers count once and only matching reports qualify", {
  papers <- data.frame(article_id = letters[1:3], event_year = 2019L)
  pairs <- tibble::tibble(
    article_id = c("a", "b", "b", "c", "a"),
    citing = c("x", "x", "y", "z", "other"),
    reports = list("r", character(), character(), character(), "r"),
    authors = list("1", "1", c("1", "2"), "3", "4"),
    year = c(2020, 2020, 2021, 2020, 2019)
  )
  data <- list(pairs = pairs, reports = list(a = "r", b = "s", c = ""))
  x <- count_cocitations(data, papers, 1:3)
  testthat::expect_equal(c(x$originals, x$pairs, x$papers, x$joint), c(2, 3, 2, 1))
  testthat::expect_equal(c(x$authors, x$joint_authors, x$mean_share), c(2, 1, 50))
})

testthat::test_that("the headline counts unique citing works and matched reports", {
  study <- analysis$growth
  data <- readRDS(project_file("data", "expansion", "citing.rds"))
  result <- analysis$cocitation
  check_keys(data$pairs, c("article_id", "citing"))
  pairs <- select_failure_citations(study, data)
  hit <- mapply(
    function(id, refs) any(data$reports[[id]] %in% refs),
    pairs$article_id,
    pairs$report_refs
  )
  testthat::expect_identical(unname(hit), pairs$hit)
  testthat::expect_equal(length(unique(pairs$citing)), 21772)
  testthat::expect_equal(length(unique(pairs$citing[hit])), 1344)
  testthat::expect_equal(sum(result$audit$original), 1634)
  testthat::expect_equal(sum(with(result$audit, original & openalex & (report | title))), 113)
})

testthat::test_that("the Crossref join retains repeated citations and missing records", {
  audit <- analysis$cocitation$audit
  sampled_links <- sample_citations(analysis$cocitation$pairs)
  testthat::expect_identical(audit$citing_doi, sampled_links$doi)
  testthat::expect_identical(audit$article_id, sampled_links$article_id)
  testthat::expect_equal(dplyr::n_distinct(audit$citing_doi), 1984L)
  testthat::expect_equal(sum(!audit$found), 29L)
})

testthat::test_that("two original records cannot multiply a citation link", {
  study <- list(papers = tibble::tibble(article_id = c("a", "a"), failed = 1, event_year = 2020, doi = "d"))
  snapshot <- list(pairs = tibble::tibble(article_id = "a", year = 2021, doi = "x", reports = list("r")))
  testthat::expect_error(
    select_failure_citations(study, snapshot),
    class = "dplyr_error_join_relationship_many_to_one"
  )
})
