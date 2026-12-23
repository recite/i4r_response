source("collection/setup.R")

out <- project_file("data", "pilot")
papers <- read_source(file.path(out, "candidates.csv"))
metadata <- read_source(file.path(out, "metadata.csv"))
flora <- read_source(file.path(source_dir, "flora_candidates.csv"))
check_keys(papers, "article_id")
check_keys(metadata, "doi")
screened <- screen_candidates(papers, metadata, flora)
write_table(screened$exclusions, file.path(out, "exclusions.csv"))
# Retain the original controls even if the index has changed since the first draw.
known <- read_source(file.path(source_dir, "comparison_articles.csv"))
extra <- dplyr::filter(
  screened$articles,
  !article_id %in% known$article_id,
  !article_id %in% screened$exclusions$article_id
)
write_table(extra, file.path(out, "extra.csv"))
print(table(screened$exclusions$reasons))
message(nrow(extra), " additional controls")
