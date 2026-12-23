testthat::test_that("the complete data reproduce the independently checked matched contrasts", {
  matched <- analysis$peer_matches
  results <- analysis$peers$results
  main <- results$estimates |>
    dplyr::filter(specification == "all_eligible", window == "three_year")
  testthat::expect_equal(main$originals, c(398L, 361L, 759L))
  testthat::expect_equal(
    main$estimate,
    c(2.538693467337, 1.997276084949, -0.541417382387),
    tolerance = 1e-8
  )
  five <- results$estimates |>
    dplyr::filter(specification == "all_eligible", window == "five_year")
  testthat::expect_equal(five$originals, c(299L, 266L, 565L))
  testthat::expect_equal(
    five$estimate,
    c(2.329319955407, 1.982769423559, -0.346550531848),
    tolerance = 1e-8
  )
  excluded <- read_source(file.path(source_dir, "comparison_manual_exclusions.csv"))
  testthat::expect_false(any(matched$matches$control_id %in% excluded$article_id))
  annual <- read_source(file.path(source_dir, "citations.csv"))
  annual$citations <- as.numeric(annual$citations)
  annual$year <- as.integer(annual$year)
  case <- matched$cases[matched$cases$window == "three_year", ][1, ]
  donors <- matched$matches |>
    dplyr::filter(article_id == case$article_id, window == "three_year")
  selected <- annual |>
    dplyr::filter(
      article_id %in% c(case$article_id, donors$control_id),
      year %in%
        c(
          seq(case$event_year - 3, case$event_year - 1),
          seq(case$event_year + 1, case$event_year + 3)
        )
    ) |>
    dplyr::mutate(period = ifelse(year < case$event_year, "pre", "post")) |>
    dplyr::group_by(article_id, period) |>
    dplyr::summarise(citations = mean(citations), .groups = "drop") |>
    tidyr::pivot_wider(names_from = period, values_from = citations) |>
    dplyr::mutate(change = post - pre)
  direct <- selected$change[selected$article_id == case$article_id] -
    mean(selected$change[selected$article_id != case$article_id])
  testthat::expect_equal(direct, case$difference_in_changes, tolerance = 1e-10)
  testthat::expect_equal(sum(matched$cases$window == "short"), 1068L)
})

testthat::test_that("equal-original weighting survives unequal numbers of reused controls", {
  rows <- lapply(seq_len(12), function(i) {
    controls <- 1L + i %% 3L
    tibble::tibble(
      case_id = paste0("case", i),
      paper_id = c(paste0("target", i), paste0("donor", seq_len(controls))),
      report_cluster = paste0("report", ceiling(i / 2)),
      outcome = if (i <= 6) "successful" else "failed",
      target = c(1L, rep(0L, controls)),
      weight = c(1, rep(1 / controls, controls)),
      change = c(i, rep(2, controls))
    )
  })
  result <- estimate_response(dplyr::bind_rows(rows))
  testthat::expect_equal(result$estimate, c(1.5, 7.5, 6), tolerance = 1e-10)
  testthat::expect_equal(unique(result$physical_papers), 15L)
  testthat::expect_equal(unique(result$report_clusters), 6L)
})

testthat::test_that("matching uses standardised baseline distances and never replaces missing follow-up", {
  histories <- list(
    target = c(`1` = 10, `2` = 14, `3` = 20),
    b = c(`1` = 8, `2` = 12, `3` = 13),
    c = c(`1` = 4, `2` = 8, `3` = 11)
  )
  matches <- rank_controls("target", c("c", "b"), histories, 1:2, limit = 1)
  expected <- mean(c(
    ((log(9) - log(11)) / (abs(log(9) - log(5)) / 2))^2,
    ((log(13) - log(15)) / (abs(log(13) - log(9)) / 2))^2
  ))
  testthat::expect_equal(matches$control_id, "b")
  testthat::expect_equal(matches$distance, expected, tolerance = 1e-9)
  histories$b["3"] <- 100000
  testthat::expect_equal(rank_controls("target", c("c", "b"), histories, 1:2, limit = 1), matches)
  histories$b <- histories$b[c("1", "2")]
  testthat::expect_error(
    compute_contrast("target", matches$control_id, histories, 1:2, 3),
    "incomplete_selected_followup"
  )
})

testthat::test_that("longer matching preserves the last-three-year outcome contrast", {
  matched <- analysis$peer_matches
  histories <- make_history(read_study_inputs()$citations)
  case <- matched$cases[matched$cases$window == "five_year", ][1, ]
  controls <- matched$matches$control_id[
    matched$matches$article_id == case$article_id & matched$matches$window == "five_year"
  ]
  ids <- c(case$article_id, controls)
  pre <- as.character(seq.int(case$event_year - 3L, case$event_year - 1L))
  post <- as.character(seq.int(case$event_year + 1L, case$event_year + 3L))
  changes <- vapply(
    ids,
    function(id) mean(histories[[id]][post]) - mean(histories[[id]][pre]),
    numeric(1)
  )
  expected <- changes[1] - mean(changes[-1])
  testthat::expect_equal(case$difference_in_changes, unname(expected), tolerance = 1e-10)
  panel <- matched$changes[
    matched$changes$article_id == case$article_id & matched$changes$window == "five_year",
  ]
  testthat::expect_equal(unname(panel$change), unname(changes), tolerance = 1e-10)
  testthat::expect_equal(
    sort(unique(matched$paths$event_time[matched$paths$window == "five_year"])),
    c(-5:-1, 1:3)
  )
})

testthat::test_that("direct changes reproduce the overlap-weighted within-year differences", {
  attempts <- analysis$peer_comparison
  cells <- attempts$papers |>
    dplyr::group_by(indexed_year, event_year) |>
    dplyr::filter(dplyr::n_distinct(failed) == 2L) |>
    dplyr::summarise(
      papers = dplyr::n(),
      weight = sum(failed) * sum(1 - failed) / papers,
      change = mean(post[failed == 1]) - mean(post[failed == 0]),
      .groups = "drop"
    )
  estimate <- subset(attempts$estimates, comparison == "Same two years" & period == "post")
  testthat::expect_equal(estimate$papers, sum(cells$papers))
  testthat::expect_equal(
    estimate$estimate,
    weighted.mean(cells$change, cells$weight),
    tolerance = 1e-9
  )
  testthat::expect_false(any(grepl(
    " NA ",
    readLines(file.path(table_dir, "attempts.tex")),
    fixed = TRUE
  )))
})

testthat::test_that("report groups respect complete DOIs and indirect links", {
  events <- data.frame(article_id = letters[1:4])
  links <- tibble::tibble(
    article_id = c("a", "b", "b", "c", "d", "d"),
    replication_doi = paste0("10.1234/", c("a;2-f", "a;2-f", "c", "c", "b;2-f", "c")),
    is_selected = c(rep(TRUE, 5), FALSE)
  )
  expected <- c(a = "10.1234/a;2-f", b = "10.1234/a;2-f", c = "10.1234/a;2-f", d = "10.1234/b;2-f")
  testthat::expect_identical(cluster_reports(events, links), expected)
  testthat::expect_identical(cluster_reports(events, links[6:1, ]), expected)
})

testthat::test_that("only missing years are treated as unavailable matches", {
  years <- list(pre = 1:2, contrast = 1:2, post = 3L)
  histories <- list(a = c("1" = 4, "2" = 5, "3" = 6), b = c("1" = 2, "2" = 4))
  fit <- fit_match("a", "b", histories, years)
  testthat::expect_identical(fit$reason, "incomplete_selected_followup")
  histories$b <- c("1" = "bad", "2" = "data")
  testthat::expect_error(fit_match("a", "b", histories, years), "type")
})
