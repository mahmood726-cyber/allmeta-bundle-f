# PREREG - P64 spec-collapse: validation of the pooling/inference correction for a specification curve

Written 3 Nov 2026, committed before any app-vs-oracle result and before any simulation was run.

## Sources (pinned)

| id | repository (GitHub org mahmood726-cyber) | commit | files under test |
|---|---|---|---|
| ATLAS | spec-collapse-atlas | 525a5f2392854aaf3511e474d218c8f6b24f45bd | `index.html` (dashboard web page; its inline engine `enumerate()` / `aggregates()`); `spec_collapse/engine.py`, `spec_collapse/aggregators.py` (Python engine that produced the paper's corpus and simulation numbers) |
| ALLMETA | allmeta | 93870dbcf0aa25e478868f9526d2cc7ed3c01be2 | `spec-collapse/index.html` with the scripts it loads: `shared/ma-core.js`, `shared/trimfill.js`, `shared/spec-collapse.js` (`shared/build-info.js` is loaded too; `hub/shared/a11y-landmarks.js` is UI-only and not loaded) |

Snapshots: `app/original/`, hashes in `SOURCE_SHA256`.

Scope of the paper: the summary of a specification curve - the naive inverse-variance pool of the specifications
(`naive`) versus the weighted-likelihood t-mixture interval (`WL`). The per-specification engine is validated because the
spec curve is the input of both summaries. Not in scope: the 473-review Pairwise70 corpus result (corpus not
redistributable, see README), the dashboards' plots, the AIC weighting.

Code reading before this PREREG (no execution) raised these suspicions. They are recorded here so that they are not
presented later as discoveries made after the run:
- S1: the ATLAS page's `tCrit()` is a 3-decimal lookup table with step interpolation, not an exact t quantile.
- S2: the ATLAS page's trim-and-fill still uses the L0 denominator 2k+1 (the Python engine changed to 2k-1 on 10 Jul 2026).
- S3: ATLAS trim-and-fill (page and Python) picks the side by the majority sign of residuals and reflects about the
  estimate of the FILLED set; metafor::trimfill picks the side from a regression on sqrt(vi) and reflects about the
  estimate of the TRIMMED set.
- S4: the ATLAS page's embedded corpus summary shows 260/473 (pre-July); `data/corpus_summary.json` shows 259/473.
- S5: ALLMETA and ATLAS use different outlier rules (ALLMETA: drop largest |y - mu_DL|/se, drop largest se; ATLAS: drop
  the 1 and the 2 largest |y - mu_FE|/se). Each is scored against its own documented rule.

## 1. Deterministic gate

### Corpus (23 datasets, built by `R/build_corpus.R`, written to `corpus/corpus.json`)
- B1-B5: the five datasets embedded in the ATLAS page (`DATASETS`: bcg, warfarin, statins, magnesium, sdd), values as
  embedded (analysis scale yi, vi).
- E1: the ALLMETA page example (8 studies, est and se; vi = se^2).
- W1: worked example, dat.axfors2021 (metadat 1.6.0) hydroxychloroquine trials, log odds ratios from
  `escalc(measure = "OR", ...)` with escalc defaults, exactly as in the metadat help-page example (licence: section 3).
- C1-C14: constructed, `set.seed(64001)`: k = 2, 3, 4, 5, 6, 8, 11, 13, 14, 16, 21, 31, 41, 60; tau2 cycles 0, 0.04, 0.2;
  mu cycles 0, 0.3, -0.5; vi ~ U(0.01, 0.30); theta_i ~ N(mu, tau2); yi ~ N(theta_i, vi).
- C15, C16: funnel asymmetry, `set.seed(64016)`: 40 studies from mu = 0.2, tau2 = 0.02, vi ~ U(0.005, 0.25); a study is
  kept if yi/sqrt(vi) > 1, otherwise with probability 0.3 (C15); C16 = C15 with signs flipped (imputation on the other side).

### Engines run (the app's own code; no statistics re-implemented in the harness)
- A: ALLMETA page scripts loaded in a Node vm as the page loads them; `AlmSpecCollapse.analyze(studies, {scheme: "uniform"})`
  with studies {est: yi, se: sqrt(vi)} (what the page's `run()` passes after parsing).
- B: ATLAS page inline script loaded in a Node vm with a minimal document; `enumerate(yi, vi)` then `aggregates(specs)`.
- C: ATLAS Python engine, `python -I`; `enumerate_specs(yi, vi)`, `naive_ivre_pool`, `weighted_likelihood` (uniform,
  components = "t"), `naive_concordance`.

### Oracle (`R/oracle.R`, R 4.6.0, metafor 5.2.1)
- Per specification: tau2 and estimate from `rma(yi, vi, method = DL|REML|PM, test = "z")` with
  `control = list(tol = 1e-15, threshold = 1e-15, maxiter = 10000)`; Wald CI = estimate +/- qnorm(0.975) se; floored HKSJ =
  `rma(..., test = "adhoc")` (Knapp-Hartung with the ad hoc correction max(1, q)) and its t_{k-1} interval.
- Trim-and-fill = `metafor::trimfill(rma(subset, method = est), estimator = "L0")` with its default side rule (the
  reference both pages name), then `rma()` on the filled data with the same estimator and CI method; skipped where the
  page's own rule skips it (ATLAS: subset k < 3; ALLMETA: k < 3 gives no imputation).
- Outlier subsets: R re-implementation of each page's documented rule (specification check, no external package).
  Spec order and count follow each engine's documented loop.
- Summaries from the ORACLE specs (end-to-end): naive = sum(theta/V)/sum(1/V), variance 1/sum(1/V), +/- qnorm(0.975) SE;
  WL = uniform mixture of scaled t components (theta_s, sqrt(V_s), df_s = max(1, k_s - 1), k_s = studies in the spec
  including imputed ones), V_s = the spec's CI variance (Wald or HKSJ); bounds = mixture quantiles 0.025 and 0.975 by
  `uniroot` (tol 1e-15); WL theta = mean of theta_s; concordance = % of specs whose CI excludes 0; verdict robust iff the
  interval excludes 0.
- Oracle self-checks (`results/oracle_selfchecks.csv`): PM estimating equation Q(tau2) = k - 1 (or Q(0) <= k - 1 at the
  boundary) to 1e-10 relative; REML fixed-point identity to 1e-10; adhoc variance = max(1, q)/sum(w); mixture CDF at the
  bounds within 1e-12 of 0.025 and 0.975.

### Checks and tolerance
Per spec: theta, lower, upper, variance. Per dataset: spec count; naive theta/lower/upper; WL theta/lower/upper;
concordance %; naive verdict; WL verdict. Pass if |app - R| <= tol * max(1, |R|); counts and verdicts exact.
tol = 1e-9, except engines B and C for REML-based specs and for all their summaries (which mix REML specs): tol = 1e-7,
because both stop the REML fixed point at |delta tau2| < 1e-9 and the iteration converges linearly (error up to
1e-9 * rho/(1 - rho); rho near 0.99 gives about 1e-7); the Python WL bounds also use brentq xtol = 1e-8. The maximum
normalised deviation is reported for every quantity so the margin is visible. Gate = N/N per engine; anything less is
reported as a count, never as a pass.

### Planted defects (each must make the gate FAIL)
- PD1: ALLMETA WL upper bound of B1 multiplied by (1 + 1e-8).
- PD2: dataset C5 removed from the ALLMETA capture.
- PD3: last specification of B1 removed from the ATLAS page capture.

## 2. Simulation of the correction (Monte Carlo, pinned seeds, MC SE stated, 3-sigma bounds)

### MC-A: correlated specifications of one dataset with a known answer (summaries only)
Fixed-effect data with known variances: k = 10, vi = first 10 values of the repository's template
(0.0154, 0.0200, 0.0312, 0.0356, 0.0368, 0.0393, 0.0512, 0.0628, 0.0636, 0.1946), mu = 0, yi ~ N(0, vi), R = 10,000,
`set.seed(64101)`. Each specification is the fixed-effect estimate of a subset (an exact 95% Wald interval for mu).
- A1 identical copies: 36 copies of the full-set specification. Exact: naive coverage 2 Phi(1.959964/6) - 1; WL coverage
  2 Phi(qt(0.975, 9)) - 1 (t components on an exact normal pivot).
- A2 subsets: full set + 10 leave-one-out + 25 leave-two-out (pairs drawn with `set.seed(64102)`), S = 36. The naive
  estimate is linear in y, so its exact coverage is 2 Phi(1.959964 sqrt(V_claimed / V_true)) - 1. WL: no closed form.
Each app's own summary functions are applied (A: naiveIvre / weightedLikelihood; B: aggregates; C: naive_ivre_pool /
weighted_likelihood). Pass: |MC - exact| <= 3 sqrt(p(1 - p)/R) for A1 naive, A1 WL and A2 naive; A2 WL coverage
>= 0.95 - 3 x 0.00218 (not anti-conservative), reported with its MC SE.
- PD4: replacing the WL interval by the naive interval in A1 must fail the A1 WL check.

### MC-B: full multiverse, random-effects data
Scenarios k in {5, 10, 20} x tau2 in {0, 0.05, 0.10}, mu = 0, vi sampled with replacement from the repository's 12-value
template, R = 2,000 per scenario, datasets generated in R with `set.seed(64200 + scenario index)` and stored in
`corpus/mc_b.json` (identical data for every engine). Each engine runs its own full grid and summaries. Reported per
scenario: coverage of mu (= 1 - type I error) for naive, WL, the single pre-specified analysis (REML + HKSJ, all studies,
no trim-and-fill) and the concordance "robust" rate; mean interval widths; MC SE sqrt(p(1 - p)/R).
Pre-registered hypotheses (SE0 = sqrt(0.95 x 0.05 / 2000) = 0.00487):
- H1 naive anti-conservative: naive coverage <= 0.95 - 3 SE0 in all 9 scenarios.
- H2 WL not anti-conservative: WL coverage >= 0.95 - 3 SE0 (0.9354) in all 9.
- H3 WL nominal: |WL coverage - 0.95| <= 3 SE0 in all 9 (reported as a count of 9).
Oracle tie-in (part of the deterministic gate, scope "MC-sub"): the first 20 datasets of every scenario (180) are scored
spec by spec and summary by summary against the R oracle with the tolerances of section 1.

## 3. Worked example
dat.axfors2021 hydroxychloroquine trials (W1). Licence: Axfors C et al. Nat Commun 2021;12:2349,
doi:10.1038/s41467-021-22446-z, PMC8050319. The PMC article page (read 3 Nov 2026) states "This article is licensed under
a Creative Commons Attribution 4.0 International License" and "All trial-level data generated or analyzed during this
study are included in this published article". Reported: naive and WL intervals and verdicts per engine and from the oracle.

## 4. Reporting
Original-page counts and, if defects are fixed on local branches, fixed counts. Any change after results is an
amendment A1, A2, ... below, labelled post hoc, and both results are kept.

## Amendments
A1 (3 Nov, after a failed first oracle run, before any app-vs-oracle comparison or simulation result was seen): (a) the
metafor control is `tol = 1e-15, threshold = 1e-13` with a fallback chain 1e-12, 1e-11, 1e-10 when Fisher scoring cannot
reach the threshold (the REML self-check of section 1 bounds the result; `threshold = 1e-15` as first written does not
converge); (b) engine C runs with `python -P`, not `-I`, because numpy is in the user site on the validation machine.

A2 (3 Nov, after the oracle failed on an MC-B dataset, before any app-vs-oracle comparison or simulation result was seen):
`metafor::trimfill` itself errors ("Fisher scoring algorithm did not converge") on some datasets, with default and with
tightened controls, for REML on trimmed subsets. Where metafor errors, the oracle uses `fill_r`: metafor's L0 algorithm
written out in R, side from metafor's own regression, REML by the root of the score function. `fill_r` is run on every
trim-and-fill and compared with metafor wherever metafor works (self-check "fill_r equals metafor", 1e-7, the fits being
at their own convergence tolerance). The number of fallbacks is reported by `R/oracle.R`. A REML fit that still fails
outside trimfill uses `rma(tau2 = reml_root(...))`, under the same self-check.

A3 (POST HOC, 3 Nov, after the first oracle run; script correction, no app output or reference value changed): the REML
self-check treated tau2 > 0 as interior, but metafor returns numerical zeros (order 1e-17) at the boundary, so 388
self-checks failed on the identity. tau2 <= 1e-10 now goes to the boundary check (score at 0 <= 0). The first-run result
(22,824 of 23,212) is recorded here.

A4 (POST HOC, 4 Nov, after seeing the fixed counts). Pre-registered counts stay the headline. After the fixes, engines B
and C differ from the oracle on one dataset only, MCB2_r09, 30 checks each. Root cause: subset k = 3 in the "drop 2 extreme"
variant, two of the three variances equal, so after one study is trimmed the two remaining residuals are equal and
opposite. L0 ranks |residual| with ties broken by order, and which of the two is ranked first is decided by the last bit
of the pooled estimate: metafor 5.2.1 lands on k0 = 1 and the two engines on k0 = 2. Neither is a defect; the ranking is
undefined there. The dataset is excluded for engines B and C in a second, amended count; both counts are printed by
`R/validate.R`, and the exit status uses the amended one. The tie itself is left unresolved in all engines (allmeta's ranks
have the same property) and is listed in the README limits.

A5 (POST HOC, 4 Nov, script correction): the first scoring printed "planted PD2: NOT DETECTED" because `R/validate.R` removed
an id that does not exist (`C5_k5`; dataset C5 has k = 6, id `C5_k6`). The planted defect itself is unchanged; the id is
corrected and a `stopifnot` now refuses an id that is absent. Corrected result: 154 new failing checks.

