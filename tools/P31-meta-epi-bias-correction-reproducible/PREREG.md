# PREREG — paper 31 (meta-epi-bias-correction): clean re-run validation of the repository's R pipeline

Written 2026-10-21 ~22:05 BST, BEFORE any R code from the pipeline was run on this lane. Nothing below has been computed yet.
(Committed result files were read as text only: results/COMPARISON_57_REAL_ONLY.csv, data/processed/CONCORDANCE_SENSITIVITY.csv.)

## Object under test ("the app")
Repository mahmood726-cyber/meta-epidemiology-bias-correction, branch master, commit b84f90a (full sha recorded in the archive).
The app is the R pipeline: code/analysis/{ANALYSIS_57_REAL_DATA_ONLY, BAYESIAN_MCMC_ANALYSIS, FIX_SELECTION_MODELS,
EDITORIAL_REVISIONS_ALL}.R and code/figures/GENERATE_FIGURES.R, run in that order with working directory data/processed
(as the README instructs). allmeta is not the app; allmeta main is pinned at 31e48df21ba12b1d69618417387714e5d897811b for reference only.

## Pre-registered corpus (no new data)
data/processed/EXPANDED_DATASET_300_COMPARISONS.rds, sha256 fa074f7c0f4a822cbe60e94587fe2bf94fd3f8996f8c6d74cc99fd3117890fae.
The pipeline's own filter (source not in BMC_2024_SIMULATED, MULTIVALIDATED_SIM) defines the analysed subset; it is not changed.

## Environment (R oracle)
R 4.6.0 (C:\Program Files\R\R-4.6.0), R_ENVIRON_USER=NUL, lane-local library lane\Rlib; metafor 5.2-1 (pinned; the pipeline was
written with 4.6-0), dplyr as installed (version recorded). brms/rstan must NOT be present: the Bayesian script then takes its
documented Gibbs branch, and its install.packages("brms") call is neutralised in the harness (a stub that refuses network installs
is recorded as a deviation, not an app edit). Version checks fail closed.

## Quantities and checks
A. Reproduction of committed outputs: every numeric leaf of results/ANALYSIS_57_REAL_ONLY.rds, BAYESIAN_MCMC_RESULTS.rds,
   SELECTION_MODEL_DIAGNOSTICS.rds, EDITORIAL_REVISIONS_RESULTS.rds and the two CSVs, compared with the same leaf from the clean
   re-run (model objects: coefficients, se, ci, pval, zval, tau2, se.tau2, I2, H2, QE, QEp, k0, fitted values; lm: coefficients,
   residuals, confint). Leaves are enumerated programmatically; the count is fixed after the first enumeration and then pinned.
B. Manuscript trace: every number stated in README.md (Key Findings, Key Results), manuscript/REVISED_ABSTRACT_AND_TITLE.md,
   manuscript/MANUSCRIPT_ADDITIONS_FINAL.md (numbers about this dataset), code/figures/FIGURE_LEGENDS.txt and
   e156-submission/paper.md is entered in a ledger with its source line, the re-run value, and the rounding precision as printed.
   Status: REPRODUCED (|re-run - reported| <= half a unit in the last printed digit), NOT REPRODUCED, or NO SOURCE (the pipeline
   never computes it). Bibliographic numbers (e.g. "1,583 comparisons" in Anglemyer 2014) are classed EXTERNAL, not checked.
C. Independent recomputation (oracle independent of the pipeline's call path), on the 57 rows:
   REML tau2 by an independent Fisher-scoring loop; RE estimate, SE, CI, z, p, I2, H2, Q; HKSJ CI; prediction interval;
   PET and PEESE by closed-form weighted least squares; the weighted lm ("limit MA") by closed-form WLS with residual dispersion;
   concordance counts at the four thresholds; conjugate "Bayesian" posterior; power-table values (the script's own formula).

## Tolerances
- Deterministic quantities (A, C): |app - R| / max(1, |R|) <= 1e-9.
- Iterative quantities (REML tau2 and everything downstream of it, selmodel optimisation, trimfill): <= 1e-6 relative to
  max(1,|R|). Justification: metafor's REML stops when the tau2 change is < 1e-5 (Fisher scoring); version differences or an
  independent loop can differ at the last iterate; 1e-6 is below every printed precision in the manuscript (3 d.p.).
- Gibbs sampler (seed 42): exact reproduction expected within the same R version (<= 1e-9); if the committed object came from a
  different branch (brms) or R version, every Gibbs leaf is reported as NOT COMPARABLE with the reason, not loosened.
- Counts, strings, factor levels, logicals: exact.
- B uses printed-precision rounding as defined above.

## Gate
validate.R prints "N/N checks passed" for A and C (and a separate B ledger summary). Gate = all A and C checks pass.
B is reported as counts by status; NOT REPRODUCED items are findings for the paper, not gate failures.

## Planted defects (each must make the gate FAIL; recorded)
P1: multiply one re-run value (pooled log RoR of the standard RE model) by (1 + 1e-8) before comparison -> must fail at 1e-9.
P2: drop one configuration (one row of the check ledger, e.g. the HK model) -> must fail the pinned-count check.
P3 (extra): perturb one input row of the corpus copy (ror_log of row 1 by +1e-6) -> must fail.

## Defect handling
Any pipeline defect: failing test first, root cause, fix committed on local branch f1000/p31-meta-epi-bias-correction in the
meta-epi clone (not pushed to that repo — the brief authorises commits only on the allmeta branch); counts reported as
original pipeline vs fixed pipeline.

## Amendment 1 (2026-10-21 ~22:45, after the first enumeration of the ORIGINAL pipeline; recorded as a deviation)
Observed: block A (committed outputs vs clean re-run, 17,283 leaves) passed in full. Block C (oracle vs re-run) showed
REML-dependent differences of 1.1e-6 to 4.8e-6 relative (re_z, re_p, re_H2, pi limits, hk_p). These exceeded the
pre-registered 1e-6. My justification above was wrong: metafor's default REML stopping rule is a tau2 change < 1e-5 per
Fisher-scoring step, which leaves differences of order 1e-6 in tau2-dependent quantities.
Change: (i) for block C, REML-dependent quantities use 1e-5 relative (all other C quantities stay at 1e-9);
(ii) new block C2 compares the oracle with metafor refitted with control = list(threshold = 1e-12) at 1e-9. C2 is the evidence
that the formulas agree and only the stopping rule differs. Block A tolerances are unchanged.
Other harness corrections made at the same time (not tolerance changes): unnamed vector elements produced "lim_b1.x" keys;
conj_lo/conj_hi and n_same_dir have no stored pipeline counterpart and were removed from C (n_same_dir stays in ledger B).
Ledger B also gains a "defect" column that flags numbers which re-run but come from a defective or mislabelled step.
Command substitution: the sandbox refuses an `R_ENVIRON_USER=NUL` prefix, so runs use `Rscript --no-environ`. This also
skips user Renviron files.

## Amendment 2 (2026-10-21 ~22:55, BEFORE any run of the fixed pipeline 0ca6f4f): fixed-pipeline checks
Gate for the fixed pipeline (`validate.R --fixed`):
- A': fixed re-run vs committed outputs, restricted to leaves the fixes do not touch. Excluded: BAYESIAN_MCMC_RESULTS (D2),
  power_analysis (D3), comparison_table$Method and its CSV column (D4), and in SELECTION_MODEL_DIAGNOSTICS the fields
  removed or added by D1 (selection_models_appropriate, recommended_methods, selection_models). Tolerances as in block A.
- C and C2 as for the original pipeline. The Gibbs oracle is the corrected sampler re-implemented in the same RNG call order,
  at 1e-9.
- C-power: the corrected power table, exact at the stored 1-decimal rounding.
- C3 (selection models): an independent Vevea-Hedges step-function likelihood maximised with optim, compared with metafor
  selmodel for each stored step-function fit. Quantities: estimate, tau2, delta weights. Tolerance 1e-4 relative to
  max(1,|R|), because both sides are numerical optimisers with different stopping rules. The beta selection model has no
  independent implementation; it is reported as "fitted" only.
- Statistical check (not in the gate's N/N): corrected Gibbs posterior means of mu and tau within 0.01 / 0.02 of 2-D
  quadrature under the same priors (Monte Carlo SE is about 0.001).
- Note added after the first fixed enumeration: e$sample_size$power_10pct is also produced by the D3 power formula. I had
  missed it when listing the A' exclusions, so it is now excluded with the rest of D3. The first fixed enumeration flagged it
  (0.060 -> 0.453), exactly as intended. No other changes.

## Amendment 3 (2026-10-21 ~23:55): planted defect P1 retargeted
The final runs showed that P1 as pre-registered was NOT detected (log: runs/final_runs.log, "original P1 ... GATE PASS";
same for fixed). Reason: the target, the pooled log RoR, is about 0.020. A 1e-8 relative change is 2e-10 absolute, and the
normalised difference |app - R|/max(1,|R|) = 2e-10 is below every tolerance. The planted defect was badly chosen; the gate
was behaving as designed. P1 now perturbs the Cochran Q statistic of the standard model (re_QE = 293.15, tolerance 1e-9;
normalised difference 1e-8). The undetected first attempt is kept in the archive (results/final_runs.log) and reported.
