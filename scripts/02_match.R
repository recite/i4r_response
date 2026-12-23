prepared <- readRDS(file.path(derived_dir, "prepared_data.rds"))
matched <- match_events(prepared$registry$events, prepared$inputs)
saveRDS(matched, file.path(derived_dir, "matched_data.rds"))
