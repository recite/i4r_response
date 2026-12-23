# Changelog

## 0.3.0

- Complete citation histories through 2025 for the original draw and add the
  December FLoRA update with separate entry and exit counts.
- Compare citation changes after failed and successful replications within
  publication and report years. Report the within-report comparison separately.
- Check journal peers and synthetic controls on withheld pre-report years.
- Generate tables with knitr and kableExtra and keep derived R objects in the
  downloadable research archive.

## 0.2.0

- Use an R-only pipeline with numbered stages, reusable functions, `renv`, and
  standard `make analysis` / `make check` commands.
- Remove the obsolete three-paper and synthetic-control analyses, their outputs,
  and migration records. Present one current study and results page.
- Consolidate source attribution and reuse terms in `data/README.md`.
- Replace the sprawling test suite with focused numerical, data-integrity and
  spending-limit checks. The R conversion preserves all 30 reported contrasts
  and their standard errors to numerical precision.

## 0.1.0

Initial exploratory citation snapshot. Collection remains incomplete.
