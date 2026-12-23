source("R/config.R")
for (module in c("data", "api", "collection", "matching")) source(file.path("R", paste0(module, ".R")))
out <- project_file("data", "pilot")
extra <- read_source(file.path(out, "extra.csv"))
extra$work_ids <- extra$openalex_id
extra$role <- "control"

response <- lapply(seq_len(nrow(extra)), function(i) acquire_history(extra[i, ], NULL, FALSE))
counts <- purrr::map_dfr(response, "annual")
receipts <- purrr::map_dfr(response, "receipt")
validate_histories(counts, receipts)
write_table(counts, file.path(out, "citations.csv"))
write_table(receipts, file.path(out, "receipts.csv"))
