# What happens after a failed replication?

The paper measures **attention** and **whether a failed replication appears in the references**.
A third question, whether later researchers still rely on the challenged claim, requires reading citing passages.

## How the samples fit together

```mermaid
flowchart TD
  A["FLoRA • 2,637 originals"] --> B["1,221 pass event and metadata checks"]
  B --> C["658 have the required history and follow-up<br/>333 failures · 325 successes"]
  C --> D["Citation growth<br/>463 comparable originals"]
  C --> E["Reference lists<br/>333 originals with failures"]
  D --> F["371 with five years of follow-up"]
  E --> G["328 cited originals<br/>21,772 distinct citing papers"]
  H["Earlier, overlapping FLoRA sample"] --> I["565 originals with journal peers"]
  J["I4R assessment records"] --> K["11 originals · 89 citing papers to review"]
```

The two branches below 658 overlap. An original can contribute to both. The
earlier sample and the I4R queue answer different questions. This is an
exploratory analysis. We chose the direct comparison after examining the
journal matches. Counts below describe the December 22, 2026 analysis.

## 1. Does citation growth slow after a failed replication?

**Unit** — one original paper. For each paper, subtract mean annual citations in
the three full years before the report from the mean in the next three full
years. Skip the report year. Five years of prior history let us look for earlier
differences in growth.

**Comparison** — group originals by indexed publication year and replication
report year. Keep groups with both outcomes. Compare changes for failures and
successes within each group. Give groups more weight when they contain more
papers on both sides. The 76 groups contain 248 failures and 215 successes.
The uncertainty calculation groups papers linked by common reports.

Annual citations rose from 19.15 to 19.35 after failures and from 16.56 to
17.59 after successes. Using unrounded values, growth differed by −0.84
citations per paper per year (95% interval −2.75 to +1.07). Dividing by
19.15 gives −4.4% of the prior rate for failures. That is a gap in growth.
Both groups gained citations.

Selection into replication limits generalization. Among attempted papers,
failure could still be related to prior criticism, methods or subjects whose
popularity was already changing. A causal reading requires that citation growth
would have been similar under the same outcome. The earlier growth gap was
+0.75 (−1.00 to +2.50), too imprecise to settle that question.

| What changes? | What we learn |
|---|---|
| No year restrictions, then same report year only | The gap moves from −0.59 to +0.51. The composition of the comparison changes along with the year restrictions. |
| Leave out the largest project | 381 papers give −0.94. This is a sensitivity check. |
| Require the same journal as well as the two years | 106 papers give +0.79. One report group contributes 82. |
| Require the same report | Nine reports cover both outcomes among 157 originals. The gap is +1.01 and one report carries 56% of the weight. |
| Extend follow-up while holding the sample fixed | For 371 originals, the gap is −0.76 in years 1–3, −1.53 in years 4–5 and −1.07 across all five. All intervals include zero. |
| Extend follow-up and omit the largest project | This gives the smaller 289-paper comparison. Changing the sample and the window together would obscure what changed. |

See [the main comparison](../scripts/02_citation_growth.R), [estimator](../R/estimation.R),
[generated table](../tabs/expanded.tex) and [additional windows and restrictions](../scripts/02_citation_growth.R).

## 2. How often do citing papers also cite the failed replication?

**Unit** — one distinct citing article or review. No successful comparison is
needed. Of 333 failed originals, 328 received citations in the following three
full years. OpenAlex recorded 1,344 of 21,772 citing papers (6.2%) citing a
matching report. A paper citing multiple originals counts once. The report must
correspond to an original that paper actually cites.

- **Weighting.** Among cited originals, the mean share per original is 11.7%
  and the median is 6.2%. For successful replications the mean is 11.8% and
  the distinct-paper share is 3.7%. The difference depends on the denominator.
- **Definition.** Count only reports linked to one original and the share is
  5.6%. Include subsequent failed reports through the citing year and it is 6.3%.
- **Placebo.** For each citation link, substitute the reports for another
  failed original assessed that year. The actual and substitute rates are
  6.31% and 0.13%. Also requiring the same journal gives 6.46% and 0.35%.
  These comparisons use links, so a paper can contribute several times.
- **Coverage.** Of 2,000 sampled links with citing DOIs, 1,634 had the original
  DOI in Crossref references. Crossref confirmed 104 of 117 OpenAlex joint
  citations by report DOI and 113 by DOI or title. It added none among 1,517
  other links. Shared gaps in publisher records remain possible.
- **Time and people.** For the same 260 failed originals, the share was 6.46%
  in years 1–3 and 6.41% in years 4–5. The author counts in the follow-up
  describe bylines. They cannot establish who knew about the replication.

See [co-citation calculations](../scripts/03_cocitation.R), [reference matching](../R/citing.R)
and [the Crossref sample](../collection/11_crossref_check.R).

## 3. What would happen without a replication report?

This separate comparison uses an earlier FLoRA roster. Its 565 originals have
peers from the same journal and year. We subtract the peers' change from each
original's change. The failure–success gap is −0.35. The direct comparison on
398 originals with both years held fixed gives −0.03 in this earlier roster.
These estimates share papers with the main analysis.

| Diagnostic | Purpose and result |
|---|---|
| Match on prior citations | 206 of 565 originals fall outside their candidate range in at least one baseline year. Controls often attract fewer citations. |
| Reserve two prior years for prediction | Synthetic weights improve citation levels but worsen mean absolute errors in growth for both groups. The synthetic growth gap is −0.38. |
| Vary matching history | Three, five, eight and ten years retain 759, 565, 295 and 213 originals. On the same 213 papers, estimates range from −2.29 to −2.03. The changing sample explains much of the apparent sensitivity. |
| Expand the candidate pool | A 12-paper pilot improves absolute growth prediction for six papers. |
| Vary dates and eligibility | Check publisher versus index dates, influential cases, prior or later assessments, control reuse, and the largest report. The short window uses two years before and one after. |

The [peer checks](../scripts/04_peer_checks.R) use the earlier roster
from [data preparation](../scripts/01_prepare_data.R). The appendix
describes the assumptions behind this comparison.

## 4. Do later authors still use the challenged finding?

The [I4R reading study](citation_context.md) concerns specific claims about
errors and corrections. None of the 658 main originals carries the I4R overlap
flag. The 38 assessment events and the 11-original reading sample are separate
from the failure–success analysis. The reading queue has 40 earlier and 49
later selections. Only six originals have a full prior year. No completed
ratings establish continued reliance.

To answer this question for FLoRA, sample citing papers both before and after
replication, including papers that omit the report. Distinguish evidence for
the disputed claim from methods, background, criticism and unrelated findings.
Track inaccessible texts. Conditioning only on papers still citing the original
would miss citations that disappeared altogether.

## How to reproduce the analyses

`make check` runs the offline analysis, tests and manuscript build. Start with
[the driver](../scripts/99_run_all.R). The offline analysis includes all
follow-up windows. [Collection](../collection/) contains the optional
downloads and imports. The [I4R sample](../context/01_sample.R) has a
separate entry point. See [data sources and provenance](../data/README.md).

## Events and outcomes

Start with all FLoRA original/report links. Verify DOIs, titles, article types,
journals and publisher dates using Crossref and OpenAlex. Select the first
recorded journal-report year across all replication attempts before filtering
by outcome or follow-up. Conflicting reports in that year produce a mixed label.
An earlier or same-year unverified report blocks confident chronology. Keep
nonbinary outcomes and exclusions in the roster.

The date is journal publication, not necessarily first public disclosure. A
working paper or public presentation may precede it. Preserve flags for earlier
reproductions, I4R overlap and later assessments. Source success criteria differ;
failure can concern only part of a paper's findings.

Count OpenAlex citing article/review works by publication year, through 2025.
Reconcile every complete annual series with its API total. Missing collection
is not zero. Individually filtered queries are used because a tested batched
reference/year aggregation did not reproduce the individual totals.

## Journal-peer comparison

The journal-peer design matches on five complete pre-report years and measures change
between the last three full calendar years before and three after the report,
excluding the report year. The shorter window has two before and one after.
Originals and controls must have been published before the first baseline year.
These windows overlap and their sample sizes must not be added.

Use fixed seeded samples of up to 20 candidates from the exact journal and indexed
publication year. Exclude known assessed originals, assessment reports,
nonresearch items, missing publisher metadata, title conflicts and current
retraction flags. This restriction can exclude later-retracted papers; it does
not establish that retained controls were free of every public criticism.

Retain complete histories from publication. Use five pre-report years for primary
matching, with three-, eight-, and ten-year sensitivity comparisons. Hold the
three-before/three-after outcome definition fixed across matching lengths; also
compare the same originals to separate matching from sample composition.
Select up to five controls using mean squared differences in baseline
log(1 + citations), standardized by donor-pool population standard deviations.
Omit constant coordinates. Round distances to ten decimal places and break ties
by paper ID. Post-report citations never enter matching. A missing eligible
control baseline blocks the comparison; missing selected follow-up does not
cause replacement. There is no result-dependent caliper.

For each original, subtract the controls' mean post-minus-pre change from the
original's change. Average these contrasts with equal weight per original,
separately by replication outcome. Counts and changes are in citations per paper
per year, not percentages.

## Uncertainty in the journal-peer comparison

Weighted least squares on change scores, with comparison fixed effects, assigns
weight one to each original and total weight one to its controls. Its two outcome
coefficients must reproduce the direct means of the original-level contrasts.
Cluster by physical paper and report: controls can be reused and reports can
cover multiple originals. Connected report bundles share a cluster. Use fixest's
nonnested parameter correction, cluster correction and minimum-cluster t degrees
of freedom. An invalid covariance produces unavailable intervals rather than a
silent repair. Intervals condition on the chosen matches and source labels.

Report baseline levels and log gaps, cases outside their candidate pool's range,
annual paths, control reuse and report concentration. Use the two years preceding
the matching window for a held-out pre-period change comparison where available.
Sensitivities omit the largest report, later FLoRA replications in the outcome window,
originals with earlier, same-year or undated reproductions or any I4R overlap, or cases outside donor support. Those restrictions
change the population being estimated.

A causal interpretation requires parallel counterfactual trends, no anticipation
and no differential coincident shocks. The current matching and pre-period
diagnostics do not establish those assumptions. Citation counts do not establish
agreement with, or reliance on, a challenged finding.

The supplement compares matching histories on the same originals and tests
larger candidate pools in a pilot.
See [the note](../ms/main.pdf) and [design source](../ms/design.tex). Five-year
matching was chosen from coverage counts after the three-year results were seen,
before examining the longer-history estimates; this is an exploratory revision.
