matched <- readRDS(file.path(derived_dir, "matched_data.rds"))
results <- estimate_study(matched)
saveRDS(results, file.path(derived_dir, "results.rds"))

prepared <- readRDS(file.path(derived_dir, "prepared_data.rds"))
design <- assess_design(prepared)
saveRDS(design, file.path(derived_dir, "design.rds"))

attempts <- compare_attempts(matched, prepared$inputs, prepared$registry$events)
saveRDS(attempts, file.path(derived_dir, "attempts.rds"))
