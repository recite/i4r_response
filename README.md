# Citation responses to replication assessments

Do citations change after a study is replicated, and does the response differ
between successful and failed replications? We compare papers with different replication
outcomes directly. We also compare each with papers from the same journal and
publication year, matching on prior citations.

[Research note (PDF)](ms/main.pdf) · [Results](docs/results.md) · [Research design](docs/study_design.md) · [Data](data/README.md)

<!-- results:start -->

In the December registry, 463 of 658 replicated papers contribute to the comparison within the same indexed publication and report years. The failed-minus-successful difference in annual citation changes is **-0.84** (95% interval [-2.75, 1.07]). This sample overlaps the original registry.

Across **565 originals**, the matched change after failed replications was **-0.35 citations per paper per year** relative to successful replications (95% interval [-2.82, 2.13]). Citation trends already differed before publication.
<!-- results:end -->

![Citation responses and uncertainty](figs/replication_estimates.png)

## Reproduce

Use R 4.6, Make, XeLaTeX, BibTeX, latexmk, and the TeX Gyre text and math fonts.

```sh
make restore
make check
```

`make paper` rebuilds the research note in `ms/main.pdf` from the same analysis;
it also requires XeLaTeX, BibTeX, and latexmk. The LaTeX source and validated
bibliography are in `ms/`.

`make restore` installs the versions in `renv.lock`. `make analysis` rebuilds the
current results and figure from committed inputs, without an API key or private
cache. `make check` also runs R lint and focused checks of numerical results,
chronology, data integrity and spending limits, then compiles the research note. `make ci-docker` runs the same
checks in the standard `rocker/r-ver:4.6.0` image.

## Files and pipeline

| Path | Purpose |
|---|---|
| `data/raw/replications/` | FLoRA records, verified metadata, comparison pools and collected citation histories |
| `data/raw/i4r/` | I4R assessment records, evidence links and collected histories |
| `data/derived/` | Rebuildable intermediate R objects; ignored by Git |
| `R/` | Reusable functions for preparation, collection, matching, estimation and reporting |
| `R/config.R` | Paths, observation windows and sampling settings |
| `scripts/01_prepare_data.R` | Validate inputs and establish first recorded report events |
| `scripts/02_match.R` | Select controls using pre-report citations and construct contrasts |
| `scripts/03_estimate.R` | Compare failed and successful attempts directly and with journal peers |
| `scripts/04_timing.R`, `scripts/05_pilot.R` | Check report dates and compare candidate pools |
| `scripts/06_synthetic.R` | Fit synthetic controls and check predictions in two unused years |
| `scripts/07_figures.R` | Render the plots using `R/theme.R` |
| `scripts/08_tables.R` | Write manuscript numbers and tables with knitr and kableExtra |
| `scripts/09_expanded_attempts.R` | Rebuild the December registry comparison and within-report analysis |
| `scripts/99_run_all.R` | Run the analysis stages in order |
| `tabs/` | Generated LaTeX tables and manuscript numbers |
| `tests/testthat/` | Numerical and data-integrity checks |

After `make analysis`, inspect the estimates and matches in R.

```r
readRDS("data/derived/attempts.rds")$estimates
readRDS("data/derived/expanded.rds")$estimates
readRDS("data/derived/results.rds")$estimates
head(readRDS("data/derived/matched_data.rds")$matches)
```

## Extend collection

```sh
Rscript scripts/10_acquire.R metadata --fetch
Rscript scripts/10_acquire.R pools --fetch
Rscript scripts/10_acquire.R histories --fetch
```

Set `OPENALEX_API_KEY` or store the key in `~/.config/openalex/api_key`.
All OpenAlex collection stages default to zero prepaid spending. An explicitly
authorized `--max-paid-usd=3` sets a cumulative cap; interrupted requests retain
reservations against it. Complete histories are reused. API credentials and
working caches stay local. `Rscript scripts/10_acquire.R sources --fetch` downloads
the pinned source CSVs using `gh` and checks their hashes.

The outcome is attention, not agreement. A later [citation-context study](docs/citation_context.md)
will examine whether citing papers rely on a challenged finding or acknowledge a
concern. No completed context ratings are reported. [Related research](docs/prior_work.md)
sets out the precedents and the potential contribution.

Code is [MIT licensed](LICENSE). Source attribution and data reuse terms are in
[data/README.md](data/README.md); citation metadata are in [CITATION.cff](CITATION.cff).
