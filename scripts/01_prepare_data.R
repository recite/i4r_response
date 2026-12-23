# The rosters overlap. Reuse a history only when both OpenAlex work IDs agree.
registry_dir <- project_file("data", "expansion")
replication_registry <- build_replication_registry(registry_dir)
eligible_originals <- replication_registry$eligible
additional_citations <- read_source(file.path(registry_dir, "citations.csv"))
citation_totals <- read_source(file.path(registry_dir, "citation_totals.csv"))
validate_histories(additional_citations, citation_totals)

has_history <- eligible_originals$reuse
stopifnot(setequal(eligible_originals$article_id[!has_history], citation_totals$article_id))
reused_citations <- read_source(file.path(source_dir, "citations.csv")) |>
  dplyr::filter(article_id %in% eligible_originals$article_id[has_history])

citation_history <- dplyr::bind_rows(reused_citations, additional_citations) |>
  make_history()
cohort <- list(
  registry = replication_registry,
  papers = select_study_papers(eligible_originals, citation_history),
  history = citation_history
)

# Journal peers are available only for the earlier roster.
peer_inputs <- read_study_inputs()
peer_registry <- build_events(peer_inputs$flora_candidates, peer_inputs$metadata)
peer_study <- list(inputs = peer_inputs, registry = peer_registry)

peer_matches <- match_events(peer_registry, peer_inputs)

peer_comparison <- compare_attempts(peer_matches, peer_inputs, peer_registry$events)
list(
  cohort = cohort,
  peer_study = peer_study,
  peer_matches = peer_matches,
  peer_comparison = peer_comparison
)
