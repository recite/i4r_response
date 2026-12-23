project_root <- rprojroot::find_root(rprojroot::has_file("DESCRIPTION"))
source(file.path(project_root, "R", "config.R"))
for (module in c("data", "events", "matching", "estimation", "citing")) {
  source(project_file("R", paste0(module, ".R")))
}
for (module in c("api", "metadata", "collection")) {
  source(project_file("collection", "R", paste0(module, ".R")))
}

analysis <- readRDS(analysis_path)
