# PREREG - P44 "The prediction gap" validation (prediction-gap)

Written and committed before any oracle or app result was computed in this archive. What had been read beforehand:
the source repository (code, tests, manuscript, committed `data/output/*`) and its git history; no per-review value
had been computed. Amendments after this commit are labelled A1, A2, ... with reasons; any amendment made after seeing
results is labelled **post hoc**, and both the pre-registered and the amended results are reported.

## 1 Objects

* **App** = `mahmood726-cyber/prediction-gap` at HEAD `323684a4d939f61b7321501f1ff764e61c65a904` (Python engine:
  `src/loader.py` + `src/pipeline.py`). Engine computations are unchanged since `61c7cc3` (2026-03-24, the commit that
  first produced the 69.8% headline); the diff to HEAD is imports, path resolution and error messages only. Both are run.
* **App's declared method** (pipeline.py, manuscript Methods): primary analysis per review chosen by the loader
  (largest-k analysis among those with any experimental events > 0, else largest k); ratio outcomes on the log scale;
  SE back-calculated from the 95% CI as (hi - lo)/(2 x 1.96); DerSimonian-Laird tau2; Wald z 95% CI; 95% PI =
  mu +/- t_{k-2, 0.975} sqrt(tau2 + SE(mu)^2); eligibility k >= 3; classes FALSE_REASSURANCE (CI excludes 0, PI does not),
  CONCORDANT_SIG, CONCORDANT_NS, HIDDEN_SIGNAL.
* **Corpus** (Pairwise70, fetched by `corpus/fetch_corpus.py`, verified by sha256; never committed, licence open):
  C501 = commit cdc933f (501 .rda; the corpus behind the 403 / 189 / 132 / 69.8% numbers in the manuscript and E156 body)
  - **primary**; C595 = commit c9115b3 (595 .rda; data identical to de39438; the corpus behind the committed
  `data/output` summary 473 / 217 / 156 / 71.9%) - secondary.

## 2 Kinds of item (listed before any count is reported)

For every corpus file the harness records exactly one kind: `load_error` (exception in the app loader),
`no_primary` (loader returned None: primary analysis has < 3 rows, or < 3 valid studies after filtering),
`k_lt_3` (loaded, k < 3; cannot occur with this loader but counted), `eligible`. Additional per-review flags:
duplicate review_id across files (counted; sensitivity keeps the highest pubN), tau2 = 0 (DL and REML separately),
REML non-estimable (metafor error or non-convergence even with step-halving), and near-null ties (a CI or PI bound
within 1e-9 of 0, where the class can flip on floating-point noise; listed, not dropped). Every reported proportion
gives numerator and denominator and states which kinds are excluded.
**k < 2 / k = 2 handling**: the PI is undefined for k < 2; under t_{k-2} it is undefined for k = 2 as well. The app
excludes k < 3; the primary headline keeps the app's k >= 3 population so that every variant is computed on the same
set. The number of files whose primary analysis yields exactly 2 valid studies (excluded by the app) is reported.

## 3 Gates (app vs R oracle; R 4.6.0, metafor 5.2.1, jsonlite 2.0.0; Python 3.13.13, numpy 2.5.4, scipy 1.18.1,
pandas 3.1.0, pyreadr 0.5.9; fail-closed version checks)

Tolerance: 1e-9 relative to max(1, |R|) for every closed-form quantity. Integer/categorical items (eligibility, k,
scale, class) must match exactly.

* **G1 - implementation fidelity** (app vs oracle of the app's declared method). Oracle: independent R extraction
  (re-implementation of the documented loader rule), metafor `rma(yi, sei=, method="DL")` for mu, SE, tau2, Q, I2,
  z-CI and p; PI computed directly with qt(0.975, k-2). Per eligible review: yi and sei vectors, mu, SE, tau2, I2,
  ci_lo, ci_hi, pi_lo, pi_hi, p, pi/ci ratio, class; per file: kind agreement; per corpus: the app's own
  `run_pipeline()` summary JSON (all counts and rounded statistics) vs the same summary recomputed from the oracle with
  the app's rounding. Reported as N/N for the original app and for any fixed app.
* **G2 - pre-registered PI formula** (Cochrane Handbook v6.5: t_{k-1}). App PI vs oracle PI = mu +/- qt(0.975, k-1)
  sqrt(tau2 + SE^2) with the app's own DL estimates. If the app uses t_{k-2}, G2 fails on every review by construction;
  the fix branch (section 6) is then scored on G2 and G1-with-k-1.
* **G3 - provenance** (published/committed numbers vs a fresh run): app `run_pipeline()` on C501 vs the 61c7cc3
  committed summary and 403-row CSV (CSV is rounded to 4 dp: tolerance 5e-5 absolute, class exact); on C595 vs the HEAD
  committed summary and 473-row CSV; manuscript/E156 numbers (403, 189, 132, 57, 214, 69.8%, 46.9%, 14.1%, mean ratio
  3.12, median 2.62, "42% at I2 < 25%", "95% at I2 50-75%", "501 reviews") vs the oracle recomputation, using the
  figure-3 band rule of `generate_figures.py` (p < 0.05 on the 6-dp rounded p, I2 rounded to 1 dp, bands [0,25),
  [25,50), [50,75), [75,100)).

## 4 Oracle self-checks (app-independent, must all pass)

S1 metafor DL vs closed-form DL (mu, SE, tau2, Q, I2) at 1e-9. S2 for REML: PI computed directly
(mu +/- qt(0.975,k-1) sqrt(tau2 + SE^2), SE = Wald SE) equals `predict(rma(..., method="REML", test="t"))` pi bounds at
1e-9 (metafor's t test uses qt(k-1) with the unadjusted SE). S3 metafor REML tau2 (control threshold 1e-10, maxiter
1000, step-halving fallback) vs an independent REML (`optimize` of the restricted log-likelihood on tau2 in
[0, 10 x max(var(y), max v)], tol 1e-12): relative tolerance 1e-6 (iterative; justification: both optimisers stop on
a step criterion, so agreement beyond ~1e-7 is not guaranteed; classification must agree except listed ties).
S4 **tau2 = 0 red flag**: for every review with tau2 = 0 the pre-registered PI must be strictly wider than the z-CI
(qt(0.975,k-1) > qnorm(0.975)). As a demonstration, not a gate, the number of reviews whose default
`predict(rma(... test="z"))` PI equals the CI exactly is reported.

## 5 Headline (pre-registered primary and sensitivities)

False-reassurance proportion = #(z-CI excludes 0 and PI includes 0) / #(z-CI excludes 0); "PI includes 0" means
pi_lo <= 0 <= pi_hi. Each with exact numerator, denominator and Wilson 95% CI.

* **H-primary**: C501, app eligibility (k >= 3), REML tau2 (metafor), Wald z-CI for significance, PI t_{k-1} with Wald SE.
* H-repo: C501, the app's formula (DL, z-CI, t_{k-2}) - must reproduce 132/189 if the manuscript is reproducible.
* S-DL-k1: DL, z-CI, t_{k-1}.  S-REML-k2: REML, z-CI, t_{k-2}.
* S-HKSJ: REML; significance from the HKSJ CI with qt(0.975,k-1) and scaling factor floored at max(1, q),
  q = sum w*(y - mu)^2/(k-1); PI t_{k-1} with Wald SE.
* S-dedup: H-primary after removing duplicate review_ids (keep highest pubN).
* C595 versions of H-primary and H-repo (H-repo must reproduce 156/217 if the committed summary is reproducible).
* I2 bands (section 3, G3 rule) for H-primary and H-repo.
If REML is non-estimable for a review, it is listed and H-primary is reported both excluding it and with DL substituted.

## 6 Fix branch rule (decided before results)

If G1 fails, the root cause is found and fixed on local branch `f1000/p44-prediction-gap` with a failing test first.
If G2 fails only because the app uses t_{k-2}, the fix makes the PI degrees of freedom k-1 (Handbook v6.5) the default,
keeps t_{k-2} available as an explicit option for reproducing the published numbers, and corrects the manuscript
sentence claiming metafor uses t_{k-1} by default (metafor's default `predict` uses z). Nothing is pushed.

## 7 Planted defects (each must make the gate FAIL)

P1 one eligible review's app pi_hi multiplied by (1 + 1e-8) -> G1 must fail. P2 one eligible review removed from the
app capture -> G1 must fail (kind/eligibility check). P3 one review's app PI recomputed with t_{k-1} instead of t_{k-2}
-> G1 must fail. P4 the app summary's n_false_reassurance increased by 1 -> G1 summary check must fail.
Reported as k/4 rejected.

## 8 Fresh copy

`Rscript R/validate.R` is re-run from a `git archive` copy of HEAD placed outside the lane, and its printout recorded.

## Amendments

* **A1 (before any result; written with the oracle code, ahead of its first run).** Added self-check S5: the
  floored HKSJ CI used by S-HKSJ is compared at 1e-9 with metafor `rma(..., method="REML", test="adhoc")` (metafor's
  Knapp-Hartung with the max(1, q) truncation), for reviews where that fit returns the same tau2 (|diff| < 1e-12).
  For the I2 bands of H-primary the Q-based I2 (the app's definition, identical for every tau2 estimator) is used.
* **A2 (post hoc, after the first run).** S-dedup's "keep the highest pubN" did not say what to do with a file that has
  no `_pubN_` suffix (35 such files in C595). The first run coerced the missing number to NA with a warning. The amended
  rule makes this explicit: an unsuffixed file counts as pub 0, and the opposite reading (keep the unsuffixed file) is
  reported as S_dedup_A2_keep_unsuffixed. On inspection (results/per_review.csv) no duplicate involves an unsuffixed
  file: the 3 eligible duplicates in C595 are pubN pairs (CD006742 pub3/pub4, CD010216 pub9/pub10, CD014544
  pub2/pub3; CD016058 pub2/pub3 is duplicated among files but not eligible), so both readings give the same result as
  the first run (135/213), and C501 has no duplicates. The amendment changes no number.
