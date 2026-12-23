testthat::test_that("synthetic controls interpolate, respect the pool, and ignore future outcomes", {
  y <- rbind(c(1, 2, 3), c(0, 0, 0), c(2, 4, 6))
  testthat::expect_equal(estimate_synthetic_weights(y), c(0.5, 0.5), tolerance = 1e-7)
  y[1, ] <- 100
  testthat::expect_equal(estimate_synthetic_weights(y), c(0, 1), tolerance = 1e-7)
  case <- data.frame(article_id = "a", event_year = 2000, report_cluster = "r", outcome = "failed")
  histories <- lapply(1:3, function(i) setNames(rep(i, 9), 1995:2003))
  names(histories) <- c("b", "a", "c")
  fit <- function() fit_synthetic_control(case, c("b", "c"), histories)$panel
  original <- fit()
  histories$a["2001"] <- 10000
  testthat::expect_equal(fit()$weight, original$weight)
  histories$a["1999"] <- 10000
  testthat::expect_equal(fit()$validation_weight, original$validation_weight)
  testthat::expect_false(isTRUE(all.equal(fit()$weight, original$weight)))
})

testthat::test_that("synthetic changes equal the contrasts reconstructed from annual paths", {
  result <- analysis$peers$synthetic
  delta <- result$paths |>
    dplyr::mutate(gap = original - fitted_control) |>
    dplyr::group_by(outcome, article_id) |>
    dplyr::summarise(
      change = mean(gap[event_time > 0]) - mean(gap[event_time %in% -3:-1]),
      .groups = "drop"
    )
  means <- tapply(delta$change, delta$outcome, mean)
  testthat::expect_equal(nrow(delta), 565L)
  testthat::expect_equal(
    result$estimates$estimate[3],
    unname(means["failed"] - means["successful"]),
    tolerance = 1e-8
  )
})
