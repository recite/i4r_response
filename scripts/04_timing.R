# A disagreement flags a record for review. Neither date proves first disclosure.
links <- readRDS(file.path(derived_dir, "prepared_data.rds"))$registry$links
links <- links[links$is_selected, ]
metadata <- read_source(file.path(source_dir, "metadata.csv"))
matched <- readRDS(file.path(derived_dir, "matched_data.rds"))
panel <- matched$changes[matched$changes$window == "five_year", ]
cases <- dplyr::distinct(panel, article_id, event_year, outcome)
review <- dplyr::inner_join(links, cases, by = "article_id", relationship = "many-to-one")
review$indexed_date <- metadata$indexed_date[match(review$replication_doi, metadata$doi)]
review$indexed_year <- parse_year(substr(review$indexed_date, 1, 4))
review$flag <- dplyr::case_when(
  is.na(review$indexed_year) ~ "unknown",
  review$indexed_year < review$event_year ~ "earlier",
  review$indexed_year == review$event_year ~ "same",
  TRUE ~ "later"
)
stopifnot(setequal(review$article_id, cases$article_id))
uncertain <- unique(review$article_id[review$flag != "same"])
stable <- estimate_response(panel[!panel$article_id %in% uncertain, ])
earlier <- unique(review$article_id[review$flag == "earlier"])
failed <- subset(matched$cases, window == "five_year" & outcome == "failed")
influential <- failed |>
  dplyr::filter(article_id %in% earlier) |>
  dplyr::slice_max(difference_in_changes, n = 2, with_ties = FALSE)
without_pair <- estimate_response(panel[!panel$article_id %in% influential$article_id, ])
saveRDS(list(review = review, agreement = stable, influential = influential, without_pair = without_pair),
        file.path(derived_dir, "timing.rds"))
