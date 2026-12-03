# PREREG - P48 repro-floor-atlas validation (written 3 Nov 2026, before any result)

Paper (plan row 48): "Can Cochrane meta-analyses be reproduced to the precision they report? A rounding-floor audit of
7,545 analyses". Source: github.com/mahmood726-cyber/repro-floor-atlas at 753ae470ea8995592f7d8ef4b63bfc70f78fac8e
(HEAD, 13 Jun 2026). Engine dependency: github.com/mahmood726-cyber/MetaAudit at
09db3a6602318fe1d1389cfaef14668838531a3a (`metaaudit/loader.py`, `metaaudit/recompute.py`; neither file changed after
16 Apr 2026, and the change on 16 Apr added empty-data-frame guards only).

Nothing below has been run on the corpus when this file is committed. Only code was read and the column names of the
595 .rda files were listed (all 595 files carry every column the app needs; the files contain per-study Cochrane
display values `Mean`, `CI.start`, `CI.end`, `Weight` but **no pooled (overall) estimate**).

## 1. Corpus

Pairwise70 (github.com/mahmood726-cyber/Pairwise70) commit c9115b3acde1a0c4df2834de3b57ce1f74322f85, `data/*.rda`
(595 files; `data/` is byte-identical to de39438, 8 Apr 2026, the corpus present when the repo's atlas run of 15 Apr
2026 was made). The licence position of Pairwise70 (Cochrane-derived) is unsettled: the archive commits a fetch script and
the SHA-256 of every input file, never the data, and no per-study input value. Captured app outputs are committed only as
SHA-256 hashes; results tables contain pooled values only for rows named in failure lists.

Unit = one meta-analysis (MA) = one (`.rda` file, `Analysis.number`) pair with at least one row, as the app defines it
(MetaAudit `split_by_analysis`). k = number of rows in the MA, including rows with missing values (app definition).
Data type per MA by the app's declared rule (`detect_data_type`): binary if all four binary columns exist and
`Experimental.cases` has a non-missing value; else continuous if `Experimental.mean` has one; else GIV if `GIV.Mean` has
one; else fall-backs in the same order. The oracle re-implements this rule in R.

Grid (app definition): each MA x scenario {A raw extraction, B forest-plot extraction} x rounding {adaptive, fixed 1, 2,
3 dp} = 8 rows per MA. Adaptive dp: scenario B -> 2; scenario A -> binary 0, continuous 1, GIV 2.

## 2. The app run

The app's own engine: `scripts/run_atlas.py` -> `repro_floor_atlas.atlas.build_atlas` with `METAAUDIT_DIR` pointing at
the pinned MetaAudit, in a Python 3.13.13 venv (numpy 2.5.4, scipy 1.18.1, pandas 3.1.0, pyreadr 0.5.9; the repo pins
no versions). Output: `atlas.csv` (the app's own CSV writer, values as Python `repr` floats). Also run: the repo's
pytest suite as shipped (README claims "21 passed").

## 3. Oracle (R 4.6.0, metafor 5.2.1)

Per study, after the scenario's rounding (below):
- binary: study invalid if any of the four counts is missing, negative, or cases > N; else
  `escalc("OR", ai, n1i, ci, n2i, add = 1/2, to = "only0", drop00 = FALSE)` (0.5 added to the four cells of a study only
  when one of its cells is zero - the app's declared rule, which equals metafor's default).
- continuous: `escalc("MD", ...)` (vi = sd1^2/n1 + sd2^2/n2), the app's declared measure for every continuous MA.
- GIV: yi = `GIV.Mean`, vi = `GIV.SE`^2.
- Scenario A: round the raw inputs (counts and N to 0 dp; means and SDs to dp; GIV yi and SE to dp), then compute yi, vi.
  Scenario B: compute yi, vi from the unrounded inputs, round yi and sqrt(vi) to dp, vi_r = (rounded SE)^2.
- Rounding definition (the app's declared "half-even round"): r(x, d) = round(x * 10^d) / 10^d with R's round at 0
  digits (IEC 60559 half-to-even), which is numpy's `np.round` algorithm. Pre-registered descriptive extra: count of
  inputs where R's `round(x, d)` differs from r(x, d).
- Pooled value: `rma(yi, vi, method = "EE")` (inverse-variance fixed effect). Studies with missing yi or vi are omitted
  (metafor default); vi = Inf gets weight 0. If metafor refuses (any vi <= 0: "Division by zero when computing the inverse
  variance weights"; or no study left) the pooled value is **undefined** and the reason is recorded.
- Truth = the same pooled value from unrounded inputs. Delta = rounded - truth; undefined if either is undefined.
- Classification (the app's declared rule, `classifier.py`): fail_fixed = undefined or |delta| >= 0.005;
  fail_adaptive = undefined or |delta| >= 0.5 x 10^-dp.

Oracle self-checks (must all pass): S1 every defined metafor pooled value equals the closed form sum(w y)/sum(w) over the
studies with finite yi and 0 < vi < Inf, relative 1e-12 of max(1,|value|); S2 every escalc yi/vi equals the closed-form
log odds ratio / mean difference (with the 0.5 rule) to 1e-12 relative.

## 4. Gates

**G1 app vs oracle** (pre-registered primary). Per atlas row (60,360 expected): truth_pooled, rounded_pooled, delta
(numeric, tolerance 1e-9 x max(1,|R|); app NaN matches oracle undefined, any other defined/undefined disagreement fails),
exceeds_fixed, exceeds_adaptive, declared_dp, k, data_type (exact). Plus coverage: the set of (ma_id, scenario,
rounding_mode) keys must be identical (each missing or extra key = 1 failed check). Reported as N passed / N checks for
the original app and, if a fix is made, for the fixed app. A not-N/N result is never called a pass.

Anticipated from code reading (before any run): `precision_floor._pool_fixed_effect` replaces any vi that is not > 0 by
machine epsilon, so a study with a **missing** vi (NaN) gets weight 1/eps and dominates the pool, and a study with vi = 0
gets the same treatment where metafor refuses; a missing yi makes the whole pooled value NaN, which `classifier.py`
counts as a reproduction failure. Whether and how often this occurs in the corpus is unknown at the time of writing.

**G2 headline provenance** (app's own re-run vs the repo's claims, exact): MAs 7,545; reviews 595; atlas rows 60,360;
focus rows (scenario B, adaptive) 7,545; fixed failures 1,079 and adaptive failures 1,079 (dashboard summary JSON);
14.3% fixed and 14.3% adaptive (README, dashboard, E156 body); per-type rates binary 12.9%, continuous 25.0%, GIV 27.0%
(`baseline.json`; commit 9decfd2 message; defined as fixed failures / focus rows of that type, 1 dp); the committed smoke
fixture `tests/fixtures/smoke_10_mas.json` (80 rows: strings and booleans exact, numbers to 1e-10 as the repo's own test);
the 50 dashboard drill-down rows (`docs/index.html`, values at 4 dp, exact string match after the app's own formatting).
Each claim is one check.

**G3 headline under the oracle** (reported, no pass/fail): the same proportions computed from oracle rows, with Wilson
95% intervals; number of undefined MAs and how many of the 1,079 (or re-run) failures are undefined rather than
|delta| >= threshold.

**D2 display-agreement definition** (pre-registered secondary, descriptive): "reproduces to the reported precision" =
the re-pooled value and the full-precision value print to the same d digits, `sprintf("%.*f", d, x)` (d = 2, focus rows),
on the app's analysis scale; for binary MAs also on the odds-ratio scale (exp). Reported as proportion not agreeing, with
Wilson 95% intervals, overall and by type. Note: this is still a rounding simulation; the corpus has no pooled Cochrane
estimate, so no definition here compares with the precision Cochrane actually printed for the pooled result.

## 5. Planted defects (each must make G1 FAIL)

P1 add 0.005 (half a unit in the last reported digit at dp = 2) to rounded_pooled and delta of the first focus row with
a defined value. P2 drop every row of the first review (alphabetical) from the app capture. P3 add 1e-8 x max(1,|R|) to
truth_pooled of one defined row. P4 flip exceeds_fixed of one row. Result reported as k of 4 rejected.

## 6. Other rules

Fixes only on local branch `f1000/p48-reprofloor` with a failing test first; never pushed. Any change to this protocol
after the first result is an amendment A1, A2, ... labelled post hoc with its reason; both the pre-registered and the
amended results are reported. Worked example only from data with a confirmed CC BY (or equivalent) licence; none from
Pairwise70.

## Amendments

**A1 (3 Nov 2026, before any result was viewed; oracle implementation).** run1 stopped inside the oracle: metafor
`escalc("MD")` refuses the whole call with "One or more group sizes are <= 0" when any study in an MA has an arm size
<= 0. The app's own run had completed (7,545 MAs, 60,360 rows) but its output was not inspected. Change: a continuous
study with a missing or non-positive arm size is omitted study by study (such a study has infinite or undefined
sampling variance, i.e. weight 0 under `rma`), the same treatment the protocol already gave invalid binary studies.
No gate, tolerance or definition changed.

**A2 (3 Nov 2026, before any result was viewed; coordinator instruction).** The local fix branch
`f1000/p48-reprofloor` (failing test f8baa85, fix 782a573) makes `_pool_fixed_effect` follow metafor EE semantics:
studies with a missing effect or variance are omitted; any vi <= 0 makes the pool undefined (NaN); vi = Inf has weight 0.
This snapshot is `app/fixed` and is the gated "fixed" app. Because the treatment of vi = 0 is a design choice for the
author, a variant `app/fixed_eps` (same fix, but vi <= 0 replaced by machine epsilon as in the original, i.e. the
near-infinite-weight limit) is also run and reported with its own G1 count and headline; it is not gated. Planted
defects are applied to the `fixed` capture. Both the original and the fixed counts are reported.

**A3 (3 Nov 2026, POST HOC, after run3 results).** run3: G1 original 467,820/482,880; fixed 482,878/482,880; fixed_eps
481,953/482,880. The 2 remaining fixed-app failures are one k = 1 continuous MA (CD014574_pub2_data, analysis 22,
scenario A, dp = 1, modes adaptive and fixed_1dp) whose rounding delta is mathematically exactly 0.05, the adaptive
threshold: the app's floating-point delta is 0.04999999999999982 (not a failure) and the oracle's lies just above 0.05
(failure). Both deltas agree within the pre-registered 1e-9 tolerance; only the boolean differs. Change: a classification
disagreement is scored as agreement when the oracle |delta| is within 1e-9 x max(1,|delta|) of the threshold. Reason:
at such a tie the side is decided by floating-point summation order, which the numeric tolerance already accepts.
The pre-registered (exact-boolean) counts remain the primary report; A3 counts are reported beside them, and the
validate.R exit status uses the A3 count of the fixed app. Also added: the headline table counts rows within that band.

**A4 (1 Dec 2026, POST HOC, after the results on the pre-registered unit and a unit-B scratch run had been seen; unit of
analysis).** Reason: in Pairwise70 `Analysis.number` restarts within each Cochrane comparison (`Analysis.group`), so 3,844
of the 7,545 (file, `Analysis.number`) groups of the pre-registered unit pool rows from more than one Cochrane comparison.
Change: with `P48_UNIT=B`, one MA = one (`.rda` file, `Analysis.group`, `Analysis.number`) triple, the Cochrane comparison
x analysis, id `<review>__G<group>.A<number>` (21,288 MAs). It is implemented identically in the MetaAudit loader of the
three app snapshots (`app/{original,fixed,fixed_eps}/metaaudit/loader.py`; diff `app/a4_loader.patch`) and in
`R/oracle.R`; a missing `Analysis.group` fails closed. Nothing else in the app, the oracle, the gates, the tolerances or
the planted defects changed. Unit B writes `results_unitB/` and checks its own capture list `captured/SHA256SUMS_unitB`
and expected values `expected/paper_values_unitB.json` (both written from the unit-B scratch run of 17 Nov 2026, which
used the same loader and oracle change). G2 (the repository's claims on its own unit) runs on the pre-registered unit
only. Four analyses behind numbers reported for unit B are added in `analysis/` and run by `validate.R` under unit B:
the number of comparisons per pre-registered group (`ngrp.R`), the control that groups holding one comparison give
identical rows under both units (`p48_control.py`), the inputs behind the original app's undefined pooled values on
unit B (`p48_und10.R`), and how many of its undefined values on the pre-registered unit lie in merged groups
(`p48_371.py`). The pre-registered unit (`P48_UNIT` unset or A), its `results/`, `captured/SHA256SUMS` and
`expected/paper_values.json` are unchanged and remain the pre-registered result.
