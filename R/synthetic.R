synthetic_weights <- function(baseline) {
  # A small penalty selects stable weights when several mixtures fit equally well.
  donors <- baseline[-1, , drop = FALSE]
  n <- nrow(donors)
  gram <- tcrossprod(donors) + diag(0.001, n)
  fit <- quadprog::solve.QP(
    gram, as.vector(donors %*% baseline[1, ]), cbind(1, diag(n)), c(1, rep(0, n)), meq = 1
  )
  w <- fit$solution
  stopifnot(min(w) > -1e-7, abs(sum(w) - 1) < 1e-7)
  w[w < 1e-9] <- 0
  w / sum(w)
}

synthetic_case <- function(case, donors, histories) {
  years <- c(-5:-1, 1:3)
  ids <- c(case$article_id, sort(unique(donors), method = "radix"))
  y <- history_matrix(ids, case$event_year + years, histories, "incomplete synthetic history")
  validation <- synthetic_weights(y[, 1:3])
  final <- synthetic_weights(y[, 1:5])
  paths <- tibble::tibble(
    article_id = case$article_id, outcome = case$outcome, event_time = years,
    original = y[1, ], predicted = as.vector(validation %*% y[-1, , drop = FALSE]),
    fitted_control = as.vector(final %*% y[-1, , drop = FALSE])
  )
  panel <- tibble::tibble(
    case_id = case$article_id, report_cluster = case$report_cluster, outcome = case$outcome,
    paper_id = ids, target = as.integer(ids == case$article_id), weight = c(1, final),
    validation_weight = c(1, validation), change = rowMeans(y[, 6:8]) - rowMeans(y[, 3:5])
  )
  list(paths = paths, panel = panel)
}

synthetic_results <- function(fits, validation) {
  panel <- purrr::map_dfr(fits, "panel")
  paths <- purrr::map_dfr(fits, "paths")
  estimates <- estimate_response(panel[panel$weight > 0, ])
  errors <- paths |>
    dplyr::filter(event_time %in% c(-2, -1)) |>
    dplyr::group_by(article_id, outcome) |>
    dplyr::summarise(level = mean(original - predicted), growth = diff(original - predicted), .groups = "drop")
  nearest <- validation |>
    dplyr::filter(matching_years == 5) |>
    dplyr::transmute(article_id, outcome, level = validation_gap, growth = validation_change)
  stopifnot(setequal(errors$article_id, nearest$article_id), nrow(errors) == nrow(nearest))
  diagnostics <- dplyr::bind_rows(Nearest = nearest, Synthetic = errors, .id = "method") |>
    dplyr::group_by(outcome, method) |>
    dplyr::summarise(
      papers = dplyr::n(), mean_gap = mean(level), mean_growth = mean(growth),
      absolute_gap = mean(abs(level)), absolute_growth = mean(abs(growth)), .groups = "drop"
    )
  list(weights = panel, paths = paths, estimates = estimates, diagnostics = diagnostics)
}
