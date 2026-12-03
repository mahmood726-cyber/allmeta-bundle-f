# prediction-gap-reproducible

Validation archive for the `prediction-gap` engine (paper P44, working title "The prediction gap: how often
significant Cochrane meta-analyses have prediction intervals spanning no effect"). The engine is Python:
`src/loader.py` (Pairwise70 loader, primary-analysis choice, SE from the 95% CI) and `src/pipeline.py`
(DerSimonian-Laird pooling, Wald 95% CI, 95% prediction interval, CI/PI concordance class, summary). The repository's
web pages hold no computation, so the engine is run in Python, importing the repository's own modules.

- Original: commit `323684a4d939f61b7321501f1ff764e61c65a904` (`app/original`). Its engine gives a byte-identical
  capture to `61c7cc3` (`app/h0_61c7cc3`), the commit that first produced the 69.8% result.
- Corrected: local branch `f1000/p44-prediction-gap`, commit `97c21d119e2595d4556f5a7a06e9870dfb7384c2` (`app/fixed`,
  `app/fix.patch`; not pushed). The failing test came first (commit `0c75265`, 3 tests failing; 26/26 pass after the fix).
- `app/committed/` holds the source repository's committed `data/output` files at `61c7cc3` (403 reviews) and at
  `323684a` (473 reviews). `app/SOURCE_SHA256` lists every snapshot file.

## One command

    Rscript --no-environ R/validate.R          # about 5 min

It verifies the corpus hashes (fetching the corpus if absent), re-runs every app capture and the app's own
`run_pipeline()` in Python and requires the captures byte-identical to `captured/SHA256SUMS`, builds the R oracle and
its self-checks, scores G1/G2/G3, runs the planted defects, writes the pre-registered analyses and compares every count
and headline with `expected/paper_values.json`. Exit 0 = GATE PASS. Version checks fail closed: R 4.6.0, metafor
5.2.1, jsonlite 2.0.0; Python 3.13.13 with numpy 2.5.4, scipy 1.18.1, pandas 3.1.0, pyreadr 0.5.9 (interpreter from
`P44_PYTHON`, default `../venv`). `P44_PW70_CLONE` may name an existing Pairwise70 clone.

## Corpus and kinds of item (`results/kinds.csv`)

Pairwise70, fetched by `corpus/fetch_corpus.py` and verified against `corpus/inputs_*.sha256`; **not redistributed**
(its licence position is not settled). C501 = commit cdc933f, the corpus behind the manuscript (403 / 189 / 132);
C595 = commit c9115b3 (data identical to de39438), the corpus behind the committed summary (473 / 217 / 156).

| item | C501 | C595 |
|---|---|---|
| .rda files | 501 | 595 |
| eligible (app rule, k >= 3) | 403 | 473 |
| primary analysis has < 3 rows | 79 | 98 |
| < 3 valid studies after extraction (of which exactly 2, where a t_(k-1) PI would exist) | 19 (9) | 24 (13) |
| load errors | 0 | 0 |
| duplicate review_id among eligible (extra copies) | 0 | 3 |
| REML non-estimable | 0 | 0 |
| tau2 = 0 among eligible: DL / REML | 146 / 120 | 168 / 139 |
| near-null ties (a bound within 1e-9 of 0) | 0 | 0 |

## Result (2 Nov 2026)

| gate | count |
|---|---|
| G1 original engine vs oracle of its declared method (DL, z-CI, t_(k-2) PI; per review, per file, summary JSON) | 38,188 of 38,188 |
| G2 original engine vs Handbook v6.5 PI (t_(k-1)) | 861 of 3,504 (PI bounds 0 of 2,628; class 861 of 876) |
| G1 corrected engine vs its declared method (DL, z-CI, t_(k-1)) | 38,188 of 38,188 |
| G2 corrected engine | 3,504 of 3,504 |
| G3 provenance (fresh runs vs committed summaries and CSVs; committed CSVs vs oracle) | 14,065 of 14,065 |
| stated numbers (manuscript, E156 body, figure 3) matching the oracle | 20 of 21 |
| oracle self-checks (closed-form DL vs metafor; REML PI vs `predict(test="t")`; REML tau2 vs independent optimiser; tau2 = 0 PI wider than z-CI; HKSJ floor vs `test="adhoc"`) | 10,197 of 10,197 |
| planted defects (pi_hi x (1+1e-8); one review dropped; t_(k-1) PI; summary count + 1) | 4 of 4 rejected |
| engine at 61c7cc3 vs 323684a (C501 capture) | identical |

The original engine is a faithful implementation of what it declares: every G2 failure is the declared t_(k-2)
critical value. G2 is the pre-registered question (Cochrane Handbook v6.5 PI), not an implementation error.

## Headline (`results/headlines.csv`; false reassurance = CI excludes 0 and PI includes 0, among CI excludes 0)

| corpus | variant | fraction | % (Wilson 95% CI) |
|---|---|---|---|
| C501 | **H-primary** (pre-registered): REML, z-CI, PI t_(k-1) | 117/185 | 63.2 (56.1 to 69.9) |
| C501 | H-repo (the repository's formula): DL, z-CI, PI t_(k-2) | 132/189 | 69.8 (63.0 to 75.9) |
| C501 | DL, z-CI, PI t_(k-1) (= corrected engine) | 126/189 | 66.7 (59.7 to 73.0) |
| C501 | REML, z-CI, PI t_(k-2) | 124/185 | 67.0 (60.0 to 73.4) |
| C501 | REML, HKSJ CI (floored, t_(k-1)) for significance, PI t_(k-1) | 79/146 | 54.1 (46.0 to 62.0) |
| C595 | H-primary | 135/213 | 63.4 (56.7 to 69.6) |
| C595 | H-repo | 156/217 | 71.9 (65.6 to 77.4) |
| C595 | H-primary, duplicates removed (keep highest pubN) | 135/213 of 470 reviews | 63.4 |

Population for every row: the app's eligible set (k >= 3), excluding no estimable review; no REML failures, no ties.
I2 bands (figure-3 rule, `results/i2_bands.csv`), C501: H-repo 33/78 (42.3%) at I2 < 25% and 41/43 (95.3%) at
50-75%; H-primary 26/76 (34.2%) and 39/43 (90.7%).

## Findings that bear on the paper (all in `expected/paper_values.json`)

- Every manuscript number (403, 189, 132, 57, 214, 69.8%, 46.9%, 14.1%, 30.2%, mean ratio 3.12, median 2.62, 42%,
  95%, 501 files) is reproduced exactly on C501 with the repository's formula; the E156 #136 body numbers (473, 217,
  156, 71.9%, 3.14, 30.7%) are reproduced on C595. Figure 3's title says "45% at low heterogeneity"; the data give
  42.3% (33/78), which is what the manuscript text says.
- The "~70%" headline depends on the PI formula: 69.8% with DL and t_(k-2); 63.2% (117/185) with the pre-registered
  REML and t_(k-1); 54.1% if significance is judged by the HKSJ CI.
- The manuscript states that "metafor uses t_(k-1) by default". It does not: metafor's default `predict()` is z-based,
  so with tau2 = 0 its PI equals the CI exactly (120 of 403 C501 reviews under REML). The repository's own
  `data/output/r_crossvalidation.csv` (`app/committed/head_323684a/`) has `overall_pass = TRUE` for 1 of 10 reviews,
  which does not support the manuscript's "agreement within 10^-4 across 10 randomly selected reviews". The fix branch
  corrects the metafor sentence only; the validation sentence is left for the author.
- The manuscript Methods and the E156 body describe DerSimonian-Laird with t_(k-2); the author's workbook rewrite says
  "DerSimonian-Laird ... using REML tau-squared estimation", which matches neither the code nor this archive's H-repo.

## Limits

- Pairwise70 is Cochrane-derived and its redistribution licence is not settled: no Pairwise70 file, and no
  per-study capture, is in this archive (`verify_archive.py` refuses them). `results/per_review.csv` holds one
  pooled summary row per review (no per-study values).
- The analysis inherits the app's choices: one primary analysis per review (largest-k analysis with events), SE
  back-calculated from rounded published CIs with 1.96, a single null of 0 on the log or raw scale.
- Worked example: none. A bounded search for a meta-analysis under a confirmed CC BY licence with per-study estimates in
  a table (PLOS ONE 10.1371/journal.pone.0142290 and 10.1371/journal.pone.0317048, both CC BY; BMC Medicine
  10.1186/s12916-017-0871-z) found per-study values only in forest-plot figures or no comparative effect, so no example
  is included.
- The corrected engine changes the default PI to t_(k-1); the published numbers stay reproducible with
  `pi_df_offset=2`. Which formula the paper reports is the author's decision.

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration and amendments A1 (before results) and A2 (post hoc, no number changed) |
| app/ | snapshots (original, 61c7cc3, fixed), `fix.patch`, committed source outputs, `SOURCE_SHA256` |
| corpus/ | `fetch_corpus.py` and `inputs_501.sha256`, `inputs_595.sha256` (the corpus itself is not included) |
| harness/ | `run_app.py` (runs the engine and the app's `run_pipeline()`), `make_expected.py` |
| R/ | `common.R` (extraction, closed forms, independent REML), `oracle.R`, `compare.R`, `analysis.R`, `validate.R` |
| captured/SHA256SUMS | hashes of the five captures (captures stay in the git-ignored `work/`) |
| results/ | gate summaries and failures per category, self-checks, kinds, headlines, I2 bands, claims, per-review classes |
| expected/paper_values.json | every gate count, headline and stated number with its source file |
| MANIFEST.sha256, verify_archive.py | inventory and its checker |

## Oracles

metafor 5.2.1 `rma(method = "DL")` and `rma(method = "REML")` (threshold 1e-10); an R re-implementation of the
documented extraction rule (not ported from the Python); PIs computed directly as mu +/- qt(0.975, df) sqrt(tau2 + se^2)
and checked against `predict(rma(..., test = "t"))`; an independent REML by `optimize` of the restricted
log-likelihood; HKSJ with the max(1, q) floor checked against `test = "adhoc"`. A default `rma()` `predict()` is
z-based and is not used as a reference. Tolerance 1e-9 relative to max(1, |R|) (REML tau2 vs the independent
optimiser: 1e-6, iterative).
