# Data

The binary success/failure analysis uses the FORRT Library of Reproduction and
Replication Attempts (FLoRA). I4R records provide an additional assessment inventory
and identify already assessed papers that should not enter comparison pools.
A source record is not automatically an eligible event or a completed comparison.

## Sources and reuse

| Source | What we use | Attribution and terms |
|---|---|---|
| FLoRA | Original/report links, source outcomes and bibliographic fields | Wallrich, Röseler and colleagues (2026), [FLoRA](https://doi.org/10.17605/OSF.IO/9R62X), [CC BY 4.0](https://forrt.org/replication-hub/flora/). |
| OpenAlex | Work identities, journals and citation histories | [OpenAlex database](https://help.openalex.org/data/how-its-built/), CC0. |
| Crossref | Publisher dates, types, titles and DOI checks | [Crossref terms](https://www.crossref.org/documentation/retrieve-metadata/#licensing): factual metadata are unrestricted; abstracts retain source copyright. |
| I4R and RePEc | Report inventory, evidence and publication references | Source URLs and retrieval receipts are in `raw/i4r/`; reports and quoted passages retain their original rights. |
| Earlier I4R coding | Computational, robustness and materials scores | [recite/i4replication](https://github.com/recite/i4replication); exact revision in `raw/replications/source_snapshots.csv`. |

The source snapshot table records revisions, URLs, checksums and retrieval dates.
FLoRA fields are selected and DOI strings normalized; publication verification
and eligibility screens are our additions. We preserve source outcome labels
rather than interpreting them as verdicts on every finding. The source providers
have not endorsed or independently validated this analysis.

Our original annotations and numerical outputs are available under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Third-party text,
including abstracts and evidence excerpts, retains its source rights and is not
covered by the project's MIT or CC BY grants. Full papers, replication packages,
credentials and private working caches are not distributed.

## Reading the tables

`raw/replications/` contains source inputs. The main files are:

- `flora_candidates.csv`: original/report links and source outcome classifications.
- `metadata.csv`: DOI and publisher-date verification for originals and reports.
- `comparison_pools.csv`, `comparison_members.csv`, `comparison_articles.csv`:
  seeded samples of up to 20 papers per journal/year and their identities.
- `comparison_exclusions.csv`: control exclusions, including reviewed nonresearch items.
- `citations.csv`: annual counts of citing OpenAlex article/review works.
- `citation_totals.csv`: collection status, count reconciliation and receipts.
- `metadata_sources.csv`: metadata request URLs, retrieval dates and checksums.
- `prior_i4r_labels.csv`: prior report-level scores with unresolved mappings retained.

`raw/i4r/` contains the source inventory and curated evidence, original-paper
identities, disclosure records and previously collected histories. These are
research inputs, not separate three-paper or synthetic-control results.

Run `make analysis` from the repository root, then load
`analysis <- readRDS("build/analysis.rds")` in R. This file is disposable.
Keep the two snapshots in `data/expansion/` because they record the references
available from OpenAlex and Crossref at collection time.

| Component of `analysis` | Contents |
|---|---|
| `growth` | Registry, study papers, estimates and changes in eligibility |
| `cocitation` | Citing papers, counts and the Crossref check |
| `followup` | Citation gaps and co-citation counts by follow-up period |
| `peer_matches` | Eligibility, matches, cases, changes and annual paths |
| `peers$results` | Estimates, descriptive summaries and dependence diagnostics |
| `peers$design` | Coverage and validation across matching histories |
| `peers$timing` | Report date checks, agreement sample, influential papers and sensitivity |
| `peer_comparison` | Changes for replicated papers, overlap by publication and report year, and direct contrasts |
| `peers$synthetic` | Donor weights, annual paths, validation errors and synthetic estimates |
| `peers$pilot` | Held-out predictions for the original and expanded pools |

`five_year` matches on five pre-report years and measures change over the last
three pre-report and first three post-report years. `three_year` uses three complete calendar years before and three after the report;
`short` uses two before and one after. All omit the report year and stop in 2025.
`article_id` identifies the original in a comparison; `control_id` identifies a
selected control. In the stacked `changes` data, `paper_id` identifies the physical
paper and `case_id` the comparison. Reused papers retain their identifiers.

`candidate_for_matching` means an event passed its screen. `contrast_available`
means the complete comparison can be calculated. `budget_stop` means a requested
history was not collected under the spending cap; it never means zero citations.
Missing source values remain missing, and duplicate keys or inconsistent year
counts stop the analysis.

The comparison screen includes a post-analysis review of journal front and
back matter, news, reviews and other nonresearch items. The manual exclusions
record the title and DOI of each item. Their original histories remain in the
collection so the screen can be audited.

## December 2026 collection and checks

The December refresh fills missing comparison histories in the original draw.
It leaves the 5,600 earlier histories intact. All requests count articles and
reviews through 2025. The index can change between retrieval dates, so the
two collection waves need not represent identical database snapshots.
The receipt for each paper records its URL, retrieval time and checksum.
The December request accounting is in `raw/replications/refresh_cost.json`.
Do not add overlapping account-level measurements to the request counts.

The citation growth estimates use the saved CSV files. To run `make analysis`,
also keep `expansion/citing.rds` and `expansion/crossref_check.rds` for the
co-citation analysis. Both files are in the repository.

The online steps are separate.
`collection/02_refresh_controls.R` caches missing responses in batches and
`collection/03_import_histories.R` verifies and incorporates them offline.
The collector defaults to zero prepaid credit. Run only one collector at a time.

The timing check in `analysis$peers$timing$review` compares each selected report's
publisher year with OpenAlex. The `agreement` component keeps originals only
when all selected links agree. Agreement does not rule out a public preprint.

For the comparison-pool pilot, `collection/04_expand_pilot.R` selects the first 12
qualifying journal-year groups by the stored hash of their query, restricting
the November counts to 41–80 papers. `collection/05_pilot_candidates.R` applies the
same screening rules as the main analysis. The original sample is retained
when the index changes. `pilot/extra.csv` holds the additional candidates and
`pilot/receipts.csv` records their citation queries. Run
`make analysis` offline to regenerate `analysis$peers$pilot`.
It fits using years −5 through −3 and evaluates levels and changes in years
−2 and −1. Each comparison uses the same original under both designs.

## Updated replication attempts

The [December 22 FLoRA snapshot](https://github.com/forrtproject/flora-validation/blob/588c531d6e33d63cdef899d2605bd244cdf104f8/output/flora.csv)
provides the replication links under `expansion/`. The same FLoRA attribution
and license above apply. We select bibliographic fields and source outcomes,
normalize DOIs, and rebuild first events. Snapshot-specific row numbers can
change, so we compare papers by original DOI. The direct analysis needs no
external matches. The earlier journal-peer results retain their original roster.

`make analysis` uses the supplied metadata and histories. The updated analysis
reuses a history only when paper and OpenAlex identifiers agree. The additional
annual counts and receipts cover the other 212 originals. For source refreshes,
`collection/07_expand_sources.R --fetch` uses gh and the pinned checksum, and
`collection/08_expand_histories.R --fetch` caches additional histories. These
optional steps share the spending ledger in `expansion/cost.json`. Reservations
are conservative upper bounds. Metadata and citation counts can change on a
later retrieval.

In `analysis$growth`, inspect `entered`, `exited`, and `registry` for
sample changes, `estimates` for the two-period comparisons, and `reports` for
each report contributing both outcomes. The report comparison excludes papers
with multiple selected reports. The same original never contributes twice to
one estimate.

## Co-citations

The OpenAlex Works API extract in `expansion/citing.rds` covers citing articles
and reviews from the year after each report through year five or 2025, whichever
comes first. The API did not supply a database release identifier. The archived
extract fixes the version used here. Dates are local collection dates in Los
Angeles. The first three years are available for every original. This pull is
separate from the annual histories used for citation growth.

Each row of `pairs` records an original and a citing OpenAlex work. The
`report_refs` list contains the subset of that work's indexed references that
match replication reports in the registry. The row's `reports` list restricts
those references to the selected reports for this original. The top-level
`reports` list records all selected IDs, including originals with no citations.
Blank IDs indicate missing coverage. Author IDs reflect the authorships in the
Works response. Raw author names and affiliations are omitted.

Run `make analysis` to generate `analysis$cocitation` and
`tabs/cocitation.tex`. The headline deduplicates citing works. For the placebo,
each original–citing work pair gets equal weight. Within a pair, each eligible
alternative original gets equal weight, including when several share a report.
The more restrictive placebo also requires the original journals to match.

`collection/11_crossref_check.R --fetch` retrieves Crossref reference DOIs for
a seeded random sample of 2,000 links with citing DOIs. The file
`expansion/crossref_check.rds` retains the DOI lists, retrieval timestamps and
response hashes. We also retain normalized report titles matched in a reference.
We require the full title as a sequence of words after removing punctuation
and case, with at least 40 characters. We exclude report titles contained in
the original title. This rule was refined after inspecting ambiguous matches.
A missing record or an absent original DOI cannot verify the
citation. OpenAlex and Crossref can share publisher metadata, so agreement
between them does not establish complete coverage.
