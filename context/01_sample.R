# Preserve the existing draw. Sample the preceding calendar year without consulting access or text.
source("R/config.R")
source(project_file("R", "data.R"))
context <- project_file("data", "raw", "context")
packets <- jsonlite::read_json(file.path(context, "claim_packets.json"))
works <- read_source(file.path(context, "works.csv"))
edges <- read_source(file.path(i4r_dir, "citation_edges.csv"))
check_keys(works, c("assessment_id", "citing_work_id"))
check_keys(edges, c("article_id", "citing_work_id"))
set.seed(20261222, sample.kind = "Rejection")
draw <- purrr::map(packets$bundles, function(packet) {
  id <- packet$assessment_id
  article <- packet$original$article_id
  disclosure <- packet$disclosure$earliest_supported_public_by
  year <- as.integer(substr(disclosure, 1, 4))
  selected <- works[works$assessment_id == id, ]
  stopifnot(
    nrow(selected) == packet$sample_size,
    all(selected$sample_year == year + 1L),
    all(selected$article_id == article)
  )
  purrr::map(c(-1L, 1L), function(offset) {
    frame <- edges[
      edges$article_id == article & edges$publication_year == year + offset,
    ]
    frame <- frame[order(frame$citing_work_id, method = "radix"), ]
    n <- nrow(frame)
    if (!n) {
      stop(
        "No citing works in a requested year. Record the empty frame before proceeding."
      )
    }
    take <- min(n, 5L)
    if (offset == 1L) {
      index <- match(selected$citing_work_id, frame$citing_work_id)
      stopifnot(
        !anyNA(index),
        length(index) == take,
        all(abs(as.numeric(selected$inclusion_probability) - take / n) < 1e-8)
      )
    } else {
      index <- sample.int(n, take)
    }
    tibble::tibble(
      assessment_id = id,
      article_id = article,
      original_doi = packet$original$doi,
      public_by = disclosure,
      period = if (offset < 0L) "before" else "after",
      frame_size = n,
      probability = take / n,
      citing_work_id = frame$citing_work_id[index],
      citing_doi = frame$citing_doi[index],
      citing_date = frame$publication_date[index]
    )
  }) |>
    purrr::list_rbind()
}) |>
  purrr::list_rbind()
originals <- read_source(file.path(i4r_dir, "articles.csv"))
draw$original_publication <- originals$publication_date[match(
  draw$article_id,
  originals$article_id
)]
draw$full_prior_year <- as.integer(substr(draw$original_publication, 1, 4)) <
  as.integer(substr(draw$public_by, 1, 4)) - 1L
check_keys(draw, c("assessment_id", "citing_work_id"))
stopifnot(sum(draw$period == "after") == nrow(works))
write_table(draw, file.path(context, "review_sample.csv"))
print(table(draw$period, draw$full_prior_year))
