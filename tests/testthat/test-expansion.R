testthat::test_that("expanded comparisons retain one row per original and reconcile the two snapshots", {
  x <- analysis$growth
  previous <- analysis$peer_comparison
  testthat::expect_equal(anyDuplicated(x$papers$article_id), 0L)
  testthat::expect_equal(nrow(x$papers), nrow(previous$papers) + nrow(x$entered) - nrow(x$exited))
  testthat::expect_equal(nrow(x$papers), 658L)
  testthat::expect_equal(sum(x$reports$weight), 1)
  testthat::expect_true(all(x$reports$failures > 0 & x$reports$successes > 0))
  testthat::expect_equal(sum(!x$registry$eligible$reuse), 212L)
  testthat::expect_false(any(grepl(
    " NA ",
    readLines(file.path(table_dir, "expanded.tex")),
    fixed = TRUE
  )))
})

testthat::test_that("the cluster correction preserves the growth gap and uses adjusted degrees of freedom", {
  adjusted <- analysis$growth$cr2
  testthat::expect_equal(adjusted$beta, analysis$followup$main$beta[1], tolerance = 1e-8)
  testthat::expect_equal(adjusted$df, 21.50753, tolerance = 1e-5)
  testthat::expect_equal(round(c(adjusted$CI_L, adjusted$CI_U), 2), c(-2.92, 1.24))
})
