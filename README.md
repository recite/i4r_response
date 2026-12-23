# Citation responses to replication assessments

Do citations grow more slowly after failed replications than after successful
ones? When later papers cite the original, how often do they cite the failed
replication too?

[Research note (PDF)](ms/main.pdf) · [Results](docs/results.md) · [Analysis map and research design](docs/study_design.md) · [Data](data/README.md)

<!-- results:start -->

Among **463 papers** grouped by original publication year and replication report year, annual citations rose after both failed and successful replications. The difference in growth was **-0.84 citations per paper per year** (failed minus successful, 95% interval [-2.75, 1.07]). We compare the three full years before each report with the three full years after it. Of 21,772 papers that cited an original in the three years after a failed replication, **1,344 (6.2%)** also cited the report.

<!-- results:end -->

The [literature review](docs/literature.md) compares the study with recent work on replication and scientific correction.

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

## Co-citation and follow-up

`make analysis` also builds
`build/followup.html` and `build/analysis.rds` offline. The citation
gaps use the original annual histories. Co-citation uses a separate OpenAlex
snapshot collected December 22, 2026. Each row in `data/expansion/citing.rds`
under `pairs` links an original to a citing article or review in the first
five full years through 2025, with matching report IDs and available author
IDs. The `reports` list maps originals to selected reports. A missing report ID
excludes the original from co-citation rates. Papers can appear in both
outcome groups. Co-citation alone cannot tell us how a finding was used.

To recollect, run `Rscript collection/09_collect_citing.R --all` with OpenAlex
credentials, then `Rscript collection/10_extract_citing.R`. The collector reuses
pages in `private-data/citing/` and limits requests to $0.50 per cache.
Recollection can change the snapshot as the index changes.

## Where to start

The [offline driver](scripts/99_run_all.R) runs these stages in order.
Each stage uses the functions loaded by the driver. Start with steps 2 and 3
to see exactly how the two main results are calculated.

| Stage | Question or output |
|---|---|
| [01 Prepare data](scripts/01_prepare_data.R) | Which originals qualify? Which histories can we reuse? |
| [02 Citation growth](scripts/02_citation_growth.R) | How much did citation growth differ over three and five years? |
| [03 Co-citation](scripts/03_cocitation.R) | How often did the citing paper reference the matching replication? Check against substitute reports and Crossref. |
| [04 Journal peers](scripts/04_peer_checks.R) | How well do peer papers predict growth? Test dates, larger pools, and synthetic controls for the appendix. |
| [05 Figures](scripts/05_figures.R) | Draw the diagnostic figures with the shared theme. |
| [06 Tables](scripts/06_tables.R) | Generate tables and manuscript values from the saved results. |
| [07 Summary](scripts/07_summary.R) | Update this page, the results summary, and the HTML tables. |

The [analysis functions](R/) include the event rules, estimators, matching
methods, reference checks, and display helpers. [Collection](collection/)
contains optional downloads and imports. The [I4R reading sample](context/01_sample.R)
is a separate study and never runs during the paper build.

The driver passes each stage’s results to the next in memory. It writes one
local file before building figures and tables so you can inspect the results
even if rendering fails. Run `make analysis` once before using the optional
collection scripts that draw samples from these results.

```r
analysis <- readRDS("build/analysis.rds")
analysis$growth$estimates
analysis$cocitation$counts
analysis$followup$main
analysis$peer_comparison$estimates
analysis$peers$results$estimates
head(analysis$peer_matches$matches)
```

## Extend collection

```sh
Rscript collection/01_acquire.R metadata --fetch
Rscript collection/01_acquire.R pools --fetch
Rscript collection/01_acquire.R histories --fetch
```

Set `OPENALEX_API_KEY` or store the key in `~/.config/openalex/api_key`.
The original journal-peer collector defaults to zero prepaid spending. An explicitly
authorized `--max-paid-usd=3` sets a cumulative cap; interrupted requests retain
reservations against it. Complete histories are reused. API credentials and
working caches stay local. `Rscript collection/01_acquire.R sources --fetch` downloads
the pinned source CSVs using `gh` and checks their hashes.

The outcome is attention, not agreement. A later [citation-context study](docs/citation_context.md)
will examine whether citing papers rely on a challenged finding or acknowledge a
concern. No completed context ratings are reported. [Related research](docs/prior_work.md)
sets out the precedents and the potential contribution.

Code is [MIT licensed](LICENSE). Source attribution and data reuse terms are in
[data/README.md](data/README.md); citation metadata are in [CITATION.cff](CITATION.cff).
