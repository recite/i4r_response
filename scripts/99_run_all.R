source("R/config.R")
for (module in c(
  "data", "events", "matching", "analysis", "attempts", "design", "expansion", "synthetic",
  "theme", "paper", "tables", "report"
)) {
  source(project_file("R", paste0(module, ".R")))
}
for (path in c(derived_dir, table_dir, figure_dir)) dir.create(path, recursive = TRUE, showWarnings = FALSE)
for (stage in c(
  "01_prepare_data", "02_match", "03_estimate", "04_timing", "05_pilot",
  "06_synthetic", "07_figures", "08_tables", "09_expanded_attempts"
)) {
  sys.source(project_file("scripts", paste0(stage, ".R")), envir = new.env(parent = globalenv()))
}
