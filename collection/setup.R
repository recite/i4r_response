source("R/config.R")
for (module in c("data", "events", "matching", "citing")) {
  source(project_file("R", paste0(module, ".R")))
}
for (module in c("api", "metadata", "collection")) {
  source(project_file("collection", "R", paste0(module, ".R")))
}
