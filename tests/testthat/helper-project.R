project_root <- rprojroot::find_root(rprojroot::has_file("DESCRIPTION"))
source(file.path(project_root, "R", "config.R"))
for (module in c(
  "synthetic.R", "data.R", "events.R", "matching.R", "analysis.R", "api.R", "metadata.R", "collection.R"
)) {
  source(project_file("R", module))
}
