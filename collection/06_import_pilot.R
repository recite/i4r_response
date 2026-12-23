source("collection/setup.R")

out <- project_file("data", "pilot")
extra <- read_source(file.path(out, "extra.csv"))
extra$work_ids <- extra$openalex_id
extra$role <- "control"

response <- lapply(seq_len(nrow(extra)), function(i) {
  acquire_history(extra[i, ], NULL, FALSE)
})
counts <- purrr::map(response, "annual") |> purrr::list_rbind()
receipts <- purrr::map(response, "receipt") |> purrr::list_rbind()
validate_histories(counts, receipts)
write_table(counts, file.path(out, "citations.csv"))
write_table(receipts, file.path(out, "receipts.csv"))
