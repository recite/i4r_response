make_history <- function(annual) {
  check_keys(annual, c("article_id", "year"))
  annual <- annual[annual$status == "complete", ]
  lapply(split(annual, annual$article_id), function(rows) {
    setNames(as.numeric(rows$citations), rows$year)
  })
}

build_history_matrix <- function(ids, years, histories, missing_reason) {
  result <- t(vapply(
    ids,
    function(id) {
      values <- histories[[id]]
      if (!all(as.character(years) %in% names(values))) {
        stop(errorCondition(missing_reason, class = "incomplete_history"))
      }
      unname(values[as.character(years)])
    },
    numeric(length(years))
  ))
  rownames(result) <- ids
  result
}

rank_controls <- function(target, donors, histories, years, limit = 5L) {
  donors <- sort(unique(donors), method = "radix")
  values <- log1p(build_history_matrix(
    c(target, donors),
    years,
    histories,
    "incomplete_baseline_histories"
  ))
  controls <- values[-1, , drop = FALSE]
  donor_sd <- sqrt(colMeans(scale(controls, scale = FALSE)^2))
  active <- donor_sd > 0
  distances <- if (any(active)) {
    gaps <- scale(
      controls[, active, drop = FALSE],
      center = values[1, active],
      scale = donor_sd[active]
    )
    rowMeans(gaps^2)
  } else {
    rep(0, length(donors))
  }
  tibble::tibble(control_id = donors, distance = unname(round(distances, 10))) |>
    dplyr::arrange(distance, control_id, .locale = "C") |>
    utils::head(limit)
}

compute_contrast <- function(target, donors, histories, pre, post) {
  values <- build_history_matrix(
    c(target, donors),
    c(pre, post),
    histories,
    "incomplete_selected_followup"
  )
  target_pre <- mean(values[1, seq_along(pre)])
  target_post <- mean(values[1, length(pre) + seq_along(post)])
  control_pre <- mean(values[-1, seq_along(pre), drop = FALSE])
  control_post <- mean(values[-1, length(pre) + seq_along(post), drop = FALSE])
  tibble::tibble(
    target_pre,
    target_post,
    control_pre,
    control_post,
    difference_in_changes = target_post - target_pre - control_post + control_pre
  )
}

was_published_before <- function(controls, year) {
  nzchar(controls$publication_date_source) &
    nzchar(controls$publication_date) &
    suppressWarnings(as.integer(substr(controls$publication_date, 1, 4))) < year
}

# Both placebo years precede the years used to choose peers.
estimate_placebo_change <- function(event, controls, candidates, histories, pre) {
  holdout <- min(pre) - c(2L, 1L)
  old_enough <- as.integer(substr(event$original_publisher_date, 1, 4)) < min(holdout) &&
    all(was_published_before(candidates[match(controls, candidates$article_id), ], min(holdout)))
  if (old_enough) {
    tryCatch(
      compute_contrast(
        event$article_id,
        controls,
        histories,
        holdout[1],
        holdout[2]
      )$difference_in_changes,
      incomplete_history = function(error) NA_real_
    )
  } else {
    NA_real_
  }
}

# Keep the same peers and weights in the regression, plots and balance checks.
summarize_match <- function(event, key, fit, donors, years, histories, candidates) {
  pre <- years$pre
  post <- years$post
  selected <- fit$selected
  target <- key$article_id
  year <- key$event_year
  window <- key$window
  pool_id <- event$pool_id
  controls <- selected$control_id
  placebo <- estimate_placebo_change(event, controls, candidates, histories, pre)
  ids <- c(target, controls)
  is_target <- ids == target
  flags <- tibble::tibble(
    report_cluster = event$report_cluster,
    has_later_assessment = !is.na(event$later_assessment_year) &&
      event$later_assessment_year <= max(post),
    has_prior_assessment = event$has_earlier_reproduction || event$has_i4r_overlap
  )
  baseline <- build_history_matrix(
    c(target, donors),
    pre,
    histories,
    "incomplete_baseline_histories"
  )
  outside <- any(
    baseline[1, ] < apply(baseline[-1, , drop = FALSE], 2, min) |
      baseline[1, ] > apply(baseline[-1, , drop = FALSE], 2, max)
  )
  values <- build_history_matrix(ids, c(pre, post), histories, "incomplete_selected_followup")
  paths <- tibble::tibble(
    event_time = c(pre, post) - year,
    target_citations = values[1, ],
    control_citations = colMeans(values[-1, , drop = FALSE])
  )
  list(
    cases = dplyr::bind_cols(
      key,
      flags,
      tibble::tibble(
        title = event$title,
        reports = event$reports,
        controls = length(controls),
        is_outside_support = outside,
        placebo_change = placebo
      ),
      fit$contrast
    ),
    matches = dplyr::bind_cols(key[rep(1, length(controls)), ], selected) |>
      dplyr::mutate(weight = 1 / length(controls), pool_id = pool_id),
    changes = dplyr::bind_cols(
      key[rep(1, length(ids)), ],
      flags[rep(1, length(ids)), ],
      tibble::tibble(
        case_id = paste(window, target, sep = "_"),
        paper_id = ids,
        target = as.integer(is_target),
        weight = ifelse(is_target, 1, 1 / length(controls)),
        change = rowMeans(values[, length(pre) + seq_along(post), drop = FALSE]) -
          rowMeans(values[, match(years$contrast, pre), drop = FALSE])
      )
    ),
    paths = dplyr::bind_cols(key[rep(1, nrow(paths)), ], paths),
    balance = dplyr::bind_cols(
      key[rep(1, length(pre)), ],
      tibble::tibble(
        year = pre,
        target_citations = values[1, seq_along(pre)],
        control_citations = colMeans(values[-1, seq_along(pre), drop = FALSE]),
        log_gap = log1p(values[1, seq_along(pre)]) -
          colMeans(log1p(values[-1, seq_along(pre), drop = FALSE]))
      )
    )
  )
}

# Use the same exclusions and publication cutoff for matching and validation.
select_eligible_donors <- function(ids, inputs, first_year) {
  ids <- unique(ids)
  candidates <- inputs$comparison_articles
  rows <- candidates[match(ids, candidates$article_id), ]
  eligible <- !ids %in% inputs$comparison_exclusions$article_id &
    was_published_before(rows, first_year)
  ids[eligible %in% TRUE]
}

screen_match <- function(event, donors, pre, post) {
  reasons <- character()
  if (max(post) > last_citation_year) {
    reasons <- c(reasons, "insufficient_complete_followup_years")
  }
  if (as.integer(substr(event$original_publisher_date, 1, 4)) >= min(pre)) {
    reasons <- c(reasons, "insufficient_full_baseline_age")
  }
  if (is.na(event$pool_id) || event$pool_status != "complete") {
    reasons <- c(reasons, "comparison_sample_unavailable")
  }
  if (!length(donors)) {
    reasons <- c(reasons, "no_eligible_controls")
  }
  reasons
}

# Missing years are a sample restriction. Unexpected errors must stop the build.
fit_match <- function(target, donors, histories, years) {
  tryCatch(
    {
      selected <- rank_controls(target, donors, histories, years$pre)
      contrast <- compute_contrast(
        target,
        selected$control_id,
        histories,
        years$contrast,
        years$post
      )
      list(selected = selected, contrast = contrast)
    },
    incomplete_history = function(error) list(reason = conditionMessage(error))
  )
}

match_events <- function(registry, inputs, windows = analysis_windows, contrast_before = 3L) {
  events <- subset(registry$events, status == "candidate_for_matching")
  histories <- make_history(inputs$citations)
  candidates <- inputs$comparison_articles
  pools <- inputs$comparison_pools |>
    dplyr::select(journal_id, indexed_year = year, type, pool_id = event_id, pool_status = status)
  events <- events |>
    dplyr::left_join(
      pools,
      by = c("journal_id", "indexed_year", "type"),
      relationship = "many-to-one"
    )
  members <- split(inputs$comparison_members$article_id, inputs$comparison_members$pool_id)
  events$report_cluster <- unname(cluster_reports(events, registry$links))
  pieces <- list()
  eligibility <- list()
  for (i in seq_len(nrow(events))) {
    event <- events[i, ]
    target <- event$article_id
    year <- event$event_year
    pool_id <- dplyr::coalesce(event$pool_id, "")
    for (window in names(windows)) {
      span <- windows[[window]]
      pre <- seq.int(year - span["before"], year - 1L)
      post <- seq.int(year + 1L, year + span["after"])
      contrast_pre <- if (is.null(contrast_before)) {
        pre
      } else {
        tail(pre, min(length(pre), contrast_before))
      }
      key <- tibble::tibble(
        article_id = target,
        window = window,
        outcome = event$outcome,
        event_year = year
      )
      years <- list(pre = pre, post = post, contrast = contrast_pre)
      donors <- select_eligible_donors(members[[pool_id]], inputs, min(pre))
      reasons <- screen_match(event, donors, pre, post)
      if (!length(reasons)) {
        fit <- fit_match(target, donors, histories, years)
        reasons <- fit$reason
      }
      eligibility[[length(eligibility) + 1L]] <- dplyr::bind_cols(
        key,
        tibble::tibble(
          pool_id,
          eligible_controls = length(donors),
          status = if (length(reasons)) paste(reasons, collapse = ";") else "contrast_available"
        )
      )
      if (length(reasons)) {
        next
      }
      pieces[[length(pieces) + 1L]] <- summarize_match(
        event,
        key,
        fit,
        donors,
        years,
        histories,
        candidates
      )
    }
  }
  if (!length(pieces)) {
    stop("No complete comparisons; no estimates generated")
  }
  result <- setNames(
    lapply(c("cases", "matches", "changes", "paths", "balance"), function(name) {
      purrr::map(pieces, name) |> purrr::list_rbind()
    }),
    c("cases", "matches", "changes", "paths", "balance")
  )
  result$eligibility <- dplyr::bind_rows(eligibility)
  result
}

estimate_response <- function(changes) {
  stopifnot(!anyDuplicated(changes[c("case_id", "paper_id")]))
  cases <- split(changes, changes$case_id)
  direct <- vapply(
    cases,
    function(x) {
      stopifnot(sum(x$target) == 1L, length(unique(x$outcome)) == 1L)
      stopifnot(abs(sum(x$weight[x$target == 0]) - 1) < 1e-8)
      stopifnot(x$weight[x$target == 1] == 1)
      x$change[x$target == 1] - sum(x$change[x$target == 0] * x$weight[x$target == 0])
    },
    numeric(1)
  )
  group <- vapply(cases, function(x) x$outcome[1], character(1))
  changes$exposed_success <- changes$target * (changes$outcome == "successful")
  changes$exposed_failed <- changes$target * (changes$outcome == "failed")
  model <- fixest::feols(
    change ~ exposed_success + exposed_failed | case_id,
    data = changes,
    weights = ~weight,
    vcov = "iid",
    notes = FALSE
  )
  coefficients <- c("exposed_success", "exposed_failed")
  estimates <- unname(stats::coef(model)[coefficients])
  expected <- c(mean(direct[group == "successful"]), mean(direct[group == "failed"]))
  if (any(!is.finite(estimates)) || max(abs(estimates - expected)) > 1e-7) {
    stop("Model does not reproduce equal-original contrasts for both groups")
  }
  reports <- length(unique(changes$report_cluster))
  papers <- length(unique(changes$paper_id))
  variance <- matrix(NA_real_, 2, 2)
  inference <- "unavailable: fewer than two clusters"
  if (min(reports, papers) > 1L) {
    variance <- stats::vcov(
      model,
      vcov = ~ paper_id + report_cluster,
      vcov_fix = FALSE,
      ssc = fixest::ssc(
        K.adj = TRUE,
        K.fixef = "nonnested",
        G.adj = TRUE,
        G.df = "min",
        t.df = "min"
      )
    )[coefficients, coefficients]
    inference <- "two-way paper/report clusters; conditional on matches and labels"
    if (
      any(!is.finite(variance)) ||
        min(eigen(variance, symmetric = TRUE, only.values = TRUE)$values) < -1e-10
    ) {
      variance[] <- NA_real_
      inference <- "unavailable: non-positive-semidefinite cluster covariance"
    }
  }
  contrasts <- list(successful = c(1, 0), failed = c(0, 1), failed_minus_successful = c(-1, 1))
  do.call(
    rbind,
    lapply(names(contrasts), function(label) {
      weights <- contrasts[[label]]
      estimate <- sum(weights * estimates)
      se <- sqrt(drop(t(weights) %*% variance %*% weights))
      critical <- stats::qt(0.975, min(reports, papers) - 1)
      data.frame(
        outcome = label,
        estimate = estimate,
        standard_error = se,
        lower = estimate - critical * se,
        upper = estimate + critical * se,
        originals = if (label == "failed_minus_successful") length(cases) else sum(group == label),
        report_clusters = reports,
        physical_papers = papers,
        inference = inference
      )
    })
  )
}

estimate_study <- function(matched) {
  estimates <- list()
  dependence <- list()
  for (window in unique(matched$changes$window)) {
    panel <- matched$changes[matched$changes$window == window, ]
    targets <- panel[panel$target == 1, ]
    sizes <- sort(table(targets$report_cluster), decreasing = TRUE)
    largest <- names(sizes)[1]
    supported <- matched$cases$article_id[
      matched$cases$window == window & !matched$cases$is_outside_support
    ]
    specifications <- list(
      all_eligible = panel,
      omit_largest_report = panel[panel$report_cluster != largest, ],
      no_later_assessment = panel[!panel$has_later_assessment, ],
      no_prior_other_assessment = panel[!panel$has_prior_assessment, ],
      within_donor_pool_range = panel[panel$article_id %in% supported, ]
    )
    for (specification in names(specifications)) {
      selected <- specifications[[specification]]
      if (!all(c("successful", "failed") %in% selected$outcome)) {
        next
      }
      estimates[[length(estimates) + 1L]] <- estimate_response(selected) |>
        dplyr::mutate(window = window, specification = specification)
    }
    donors <- panel[panel$target == 0, ]
    dependence[[window]] <- tibble::tibble(
      window,
      originals = nrow(targets),
      report_clusters = length(sizes),
      largest_report = largest,
      largest_report_originals = as.integer(sizes[1]),
      largest_report_share = as.integer(sizes[1]) / nrow(targets),
      distinct_controls = length(unique(donors$paper_id)),
      maximum_control_reuse = max(table(donors$paper_id))
    )
  }
  descriptive <- matched$cases |>
    dplyr::group_by(window, outcome) |>
    dplyr::summarise(
      originals = dplyr::n(),
      reports = dplyr::n_distinct(report_cluster),
      mean_change = mean(difference_in_changes),
      median_change = median(difference_in_changes),
      mean_target_pre = mean(target_pre),
      mean_target_post = mean(target_post),
      mean_control_pre = mean(control_pre),
      mean_control_post = mean(control_post),
      outside_support = sum(is_outside_support),
      placebo_originals = sum(!is.na(placebo_change)),
      mean_placebo_change = mean(placebo_change, na.rm = TRUE),
      .groups = "drop"
    )
  list(
    estimates = dplyr::bind_rows(estimates),
    dependence = dplyr::bind_rows(dependence),
    descriptive = descriptive
  )
}

estimate_synthetic_weights <- function(baseline) {
  # A small penalty selects stable weights when several mixtures fit equally well.
  donors <- baseline[-1, , drop = FALSE]
  n_donors <- nrow(donors)
  gram <- tcrossprod(donors) + diag(0.001, n_donors)
  fit <- quadprog::solve.QP(
    gram,
    as.vector(donors %*% baseline[1, ]),
    cbind(1, diag(n_donors)),
    c(1, rep(0, n_donors)),
    meq = 1
  )
  weights <- fit$solution
  stopifnot(min(weights) > -1e-7, abs(sum(weights) - 1) < 1e-7)
  weights[weights < 1e-9] <- 0
  weights / sum(weights)
}

fit_synthetic_control <- function(case, donors, histories) {
  years <- c(-5:-1, 1:3)
  ids <- c(case$article_id, sort(unique(donors), method = "radix"))
  annual_citations <- build_history_matrix(
    ids,
    case$event_year + years,
    histories,
    "incomplete synthetic history"
  )
  validation_weights <- estimate_synthetic_weights(annual_citations[, 1:3])
  fitted_weights <- estimate_synthetic_weights(annual_citations[, 1:5])
  paths <- tibble::tibble(
    article_id = case$article_id,
    outcome = case$outcome,
    event_time = years,
    original = annual_citations[1, ],
    predicted = as.vector(validation_weights %*% annual_citations[-1, , drop = FALSE]),
    fitted_control = as.vector(fitted_weights %*% annual_citations[-1, , drop = FALSE])
  )
  panel <- tibble::tibble(
    case_id = case$article_id,
    report_cluster = case$report_cluster,
    outcome = case$outcome,
    paper_id = ids,
    target = as.integer(ids == case$article_id),
    weight = c(1, fitted_weights),
    validation_weight = c(1, validation_weights),
    change = rowMeans(annual_citations[, 6:8]) - rowMeans(annual_citations[, 3:5])
  )
  list(paths = paths, panel = panel)
}

summarize_synthetic_controls <- function(fits, validation) {
  panel <- purrr::map(fits, "panel") |> purrr::list_rbind()
  paths <- purrr::map(fits, "paths") |> purrr::list_rbind()
  estimates <- estimate_response(panel[panel$weight > 0, ])
  errors <- paths |>
    dplyr::filter(event_time %in% c(-2, -1)) |>
    dplyr::group_by(article_id, outcome) |>
    dplyr::summarise(
      level = mean(original - predicted),
      growth = diff(original - predicted),
      .groups = "drop"
    )
  nearest <- validation |>
    dplyr::filter(matching_years == 5) |>
    dplyr::transmute(article_id, outcome, level = validation_gap, growth = validation_change)
  stopifnot(setequal(errors$article_id, nearest$article_id), nrow(errors) == nrow(nearest))
  diagnostics <- dplyr::bind_rows(Nearest = nearest, Synthetic = errors, .id = "method") |>
    dplyr::group_by(outcome, method) |>
    dplyr::summarise(
      papers = dplyr::n(),
      mean_gap = mean(level),
      mean_growth = mean(growth),
      absolute_gap = mean(abs(level)),
      absolute_growth = mean(abs(growth)),
      .groups = "drop"
    )
  list(weights = panel, paths = paths, estimates = estimates, diagnostics = diagnostics)
}
