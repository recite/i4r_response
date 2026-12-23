inputs <- read_study_inputs()
registry <- build_events(inputs$flora_candidates, inputs$metadata)
saveRDS(list(inputs = inputs, registry = registry), file.path(derived_dir, "prepared_data.rds"))
