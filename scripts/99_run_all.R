source("R/config.R")
for (module in c("data", "events", "matching", "estimation", "citing", "theme", "tables")) {
  source(project_file("R", paste0(module, ".R")))
}
for (path in c(dirname(analysis_path), table_dir, figure_dir)) {
  dir.create(path, recursive = TRUE, showWarnings = FALSE)
}

# Each stage sees earlier results, but its temporary variables stay local.
run_stage <- function(script) {
  elapsed <- system.time({
    stage <- source(project_file("scripts", script), local = new.env(parent = globalenv()))
  })
  message(sprintf("%s  %.1f seconds", script, elapsed[["elapsed"]]))
  stage$value
}

samples <- run_stage("01_prepare_data.R")
growth <- run_stage("02_citation_growth.R")
citations <- run_stage("03_cocitation.R")
peers <- run_stage("04_peer_checks.R")

analysis <- list(
  growth = growth$study,
  cocitation = citations$cocitation,
  followup = citations$followup,
  peer_matches = samples$peer_matches,
  peer_comparison = samples$peer_comparison,
  peers = peers
)
saveRDS(analysis, analysis_path)

invisible(run_stage("05_figures.R"))
invisible(run_stage("06_tables.R"))
invisible(run_stage("07_summary.R"))
