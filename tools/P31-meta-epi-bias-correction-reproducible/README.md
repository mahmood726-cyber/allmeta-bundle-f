# Meta-epidemiological bias-correction pipeline: clean re-run, independent checks and corrections

**Validated software.** The R pipeline in https://github.com/mahmood726-cyber/meta-epidemiology-bias-correction:
- `app/original/` is commit `b84f90a8c74a06b73a8a021128b53e105b133dca` (branch master, as committed, from `git archive`).
- `app/fixed/` is the same tree plus two local commits: `e3c7e31`, the failing-first regression tests, and `0ca6f4f`, the
  corrections (`bench/patches/`, `bench/fixes.bundle`).

At archive build time the corrections were **not** pushed to or merged into that repository. The allmeta suite is not the
object under test; its main branch was at `31e48df21ba12b1d69618417387714e5d897811b` when this work was done.
Release: allmeta v1.10.0, https://github.com/mahmood726-cyber/allmeta/releases/tag/v1.10.0; DOI 10.5281/zenodo.24515927.

## Scope
1. **As committed.** Does a clean re-run of the five scripts (README order, R 4.6.0, metafor 5.2-1) reproduce every
   committed result value? Do independent recomputations agree? Which of the 102 numbers stated in the repository text can
   be traced to the code?
2. **Corrected.** Does the corrected pipeline agree with independent implementations, including a step-function
   selection-model likelihood and quadrature of the Bayesian posterior?

The corpus is the repository's own committed `data/processed/EXPANDED_DATASET_300_COMPARISONS.rds`
(sha256 `fa074f7c0f4a822cbe60e94587fe2bf94fd3f8996f8c6d74cc99fd3117890fae`). The pipeline analyses its 57 rows not labelled
as simulated. No data were added.

## Results (pinned in `expected/paper_values.csv`)
| | Checks | Passed |
|---|---:|---:|
| Original pipeline (b84f90a): A committed values vs re-run 17,283 · C oracle 71 · C2 tight-REML metafor 29 | 17,383 | 17,383 |
| Corrected pipeline (0ca6f4f): A' 1,232 · C 71 · C2 29 · C-power 8 · C3 selection-model likelihood 17 | 1,357 | 1,357 |
| Ledger B: numbers stated in README / manuscript files / figure legends / e156 paper | 102 | 89 reproduced, 11 not, 2 no source |

Sixteen of the 89 reproduced numbers come from the defects below. Planted defects P1 (one value ×(1+1e-8)), P2 (one
configuration dropped) and P3 (one input +1e-6) must each make the gate fail, in both modes. The first P1 target was too
small to be detectable; see PREREG.md amendment 3 and `results/final_runs.log`.

## Defects found and fixed (tests: `app/fixed/tests/test_defects.R`, 7/7 fail on e3c7e31, 7/7 pass on 0ca6f4f)
| # | Defect | As committed | Corrected |
|---|---|---|---|
| D1 | `round(coef(selmodel))` errors because coef() returns a list; every selection model was reported "FAILED" | "selection models fail" | 6 fits; step-function RoR 1.022–1.156, LRT p 0.30–0.98 |
| D2 | Gibbs τ² step used Σ(y−μ)²/(2v), not the random-effects full conditional | RoR 1.033 (0.534–2.007), posterior τ 3.60 | RoR 1.017 (0.916–1.136), τ 0.340 (quadrature 0.341) |
| D3 | power used sqrt(se²/k + τ²) | 6.0% for RoR 0.90 | 45.3% |
| D4 | weighted lm(y ~ se) labelled "Limit meta-analysis"; fixed-effect conjugate row labelled "Bayesian" | labels | "PET (multiplicative WLS)", "Conjugate fixed-effect" |

Also documented (not code changes): the bias-corrected median 0.887 double-counts PET and includes the conjugate row (D5).
The README labels 8 rows IMPACT-HTA although the data label them BMC_2022 (D6). The corpus rows carry no study identifiers.

## Reproduce
Requirements: R 4.6.0 with exactly metafor 5.2.1 and dplyr 1.2.1, and no brms or rstan. Python 3 (standard library) for
the verifier. No network. From the archive root:
```text
Rscript --no-environ validate.R
python analysis/verify_archive.py
```
`validate.R` refuses a pre-existing `.validate-work/` and checks the R and package versions and the corpus hash. It then
re-runs both pipelines from `app/`, recomputes every check, runs the three planted defects in each mode, and compares all
counts with `expected/paper_values.csv`. Its last lines are:
```text
Original pipeline (b84f90a): 17383/17383 checks passed
Fixed pipeline (0ca6f4f):    1357/1357 checks passed
VALIDATION PASSED (all counts match expected/paper_values.csv; 6/6 planted defects rejected)
```
`verify_archive.py` checks the SHA-256 inventory (`SOURCE_SHA256.json`), checks that `app/original` and `app/fixed` match
their git blob manifests, and checks that `app/original` plus `bench/patches/*.patch` reproduces `app/fixed` byte for byte.

## Limits
- Corpus provenance cannot be checked. The README attributes 49 comparisons to an article whose cited title concerns
  depression in dementia, the 8 "IMPACT-HTA" rows are labelled BMC_2022, and no row carries a study identifier. The data
  serve here only as a software-validation corpus; no substantive conclusion about observational studies is supported.
- REML-dependent quantities agree with the oracle to 1e-5 (metafor's default stopping rule; PREREG amendment 1), and to
  1e-9 when metafor is refitted at threshold 1e-12 (block C2). Selection models agree to 1e-4 (two optimisers). The beta
  selection model has no independent implementation.
- Rücker's limit meta-analysis (metasens) was not run, and the data were not re-extracted from source articles.
- Runs used R 4.6.0 on Windows with `Rscript --no-environ` (the lane sandbox refused an `R_ENVIRON_USER=NUL` prefix).
  Other R or package versions are refused, not assumed equivalent.
- Figures (`figures/`) are drawn by `analysis/make_figures.R` from the corrected run's own result files. Figure 1 reuses the
  pipeline's own forest() call. The pipeline is an R program and has no web page, so no browser capture applies.

## Layout
`app/` holds the two snapshots, `app-manifest.json` (SHA-256 and git blob ids) and the upstream licence. `analysis/`
holds the run, comparison, oracle, figure and verifier code, `ledger_reported.csv` (the 102 stated numbers with their
source lines) and `pinned_counts.csv`. `bench/` holds the fix patches and git bundle. `results/` holds the final run
logs, result files, check tables, ledgers, `final_runs.log`, `trace_values.csv` and the paper tables. `expected/` pins the
counts. `PREREG.md` is the pre-registration with three dated amendments. MIT licence for the archive tooling (`LICENSE`).
