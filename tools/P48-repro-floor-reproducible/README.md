# repro-floor-reproducible

Validation archive for **repro-floor-atlas** (github.com/mahmood726-cyber/repro-floor-atlas, commit
753ae470ea8995592f7d8ef4b63bfc70f78fac8e) and its engine dependency **MetaAudit** (commit
09db3a6602318fe1d1389cfaef14668838531a3a). The tool rounds the per-study inputs of each Cochrane meta-analysis (MA) in the
Pairwise70 corpus, re-pools them by inverse-variance fixed effect, and classifies the change in the pooled value
(|delta|) against a rounding threshold. Headline claimed by the repository: 14.3% of 7,545 MAs have |delta| > 0.005 under
"forest-plot extraction" (binary 12.9%, continuous 25.0%, GIV 27.0%).

## Commands

    Rscript --no-environ R/validate.R                  # unit A, the pre-registered unit (default)
    P48_UNIT=B Rscript --no-environ R/validate.R       # unit B, PREREG A4 (post hoc); run after unit A

Fetches and verifies the corpus (`corpus/fetch_corpus.py`, 595 SHA-256 hashes; set `P48_PW70_CLONE` to reuse a local
Pairwise70 clone), runs the app's own engine (`scripts/run_atlas.py`, through `harness/run_app.py`) for the original,
fixed and variant snapshots, runs the R oracle, scores the gates, runs the planted defects and checks every number in
`expected/paper_values.json`. Captured outputs must be byte-identical to `captured/SHA256SUMS`. Version checks fail
closed: R 4.6.0, metafor 5.2.1, jsonlite 2.0.0; Python 3.13.13 with numpy 2.5.4, scipy 1.18.1, pandas 3.1.0,
pyreadr 0.5.9 (`P48_PYTHON`, default `../venv/Scripts/python.exe`). About 12 minutes for unit A.
Exit 0 = GATE PASS.

`P48_UNIT=B` (PREREG A4, post hoc) runs the same app snapshots and oracle with one meta-analysis = one Cochrane
comparison x analysis, writes `work/unitB/` and `results_unitB/`, checks the captures against
`captured/SHA256SUMS_unitB` and every number against `expected/paper_values_unitB.json`, skips G2 (which is about the
repository's own unit), and runs the four A4 analyses in `analysis/`, which read the unit-A `work/` outputs; so run
unit A first. About 40 minutes.

## Results (3 Nov 2026)

| gate | original app (753ae47) | fixed app (782a573) | variant fixed_eps |
|---|---|---|---|
| G1 app vs metafor, pre-registered exact booleans | 467,820 / 482,880 | 482,878 / 482,880 | 481,953 / 482,880 |
| G1 with post-hoc threshold-tie rule (PREREG A3) | 467,822 / 482,880 | **482,880 / 482,880** | 481,955 / 482,880 |

- G2, the repository's claims re-run with its own code: 13/13 reproduced exactly (7,545 MAs, 595 reviews, 60,360 rows,
  1,079 failures = 14.3%, binary 12.9%, continuous 25.0%, GIV 27.0%, the 80-row smoke fixture, the 50 dashboard rows).
- Oracle self-checks 576,960 / 576,960 (metafor vs closed form, escalc vs closed form, refusal consistency).
- Planted defects 4 / 4 rejected (`results/planted.csv`).
- The repository's test suite as shipped: 17 passed, 4 skipped (`tests/conftest.py` hardcodes a local corpus path and
  ignores `PAIRWISE70_DIR`, so the corpus tests, including the regression test, never run; the README says 21 passed).
  With the fix branch: 22 passed, 4 skipped.

### Headline under the oracle (G3, scenario B, adaptive, `results/headlines.csv`)

| | repo engine | metafor oracle | fixed app | fixed_eps variant |
|---|---|---|---|---|
| failures / 7,545 | 1,079 (14.3%) | 751 (10.0%; Wilson 9.30-10.65) | 751 (10.0%) | 742 (9.8%) |
| binary (6,687) | 862 (12.9%) | 556 (8.3%) | 556 (8.3%) | 556 (8.3%) |
| continuous (743) | 186 (25.0%) | 163 (21.9%) | 163 (21.9%) | 155 (20.9%) |
| GIV (115) | 31 (27.0%) | 32 (27.8%) | 32 (27.8%) | 31 (27.0%) |
| of which pooled value undefined | 371 | 12 | 12 | 0 |

The repository's numbers are what its code computes, but the code has a defect (below): 371 of its 1,079 "failures"
are MAs whose pooled value is NaN because a study row has a missing effect (metafor omits that study and pools the
rest). Against the oracle, 336 focus MAs are failures for the app only and 8 for the oracle only. Under metafor's
handling the headline is 10.0%, not 14.3%. (In this corpus no study has a usable effect with a missing variance, so the
"missing variance takes all the weight" branch of the defect, shown by the new tests, does not change any value here.)

Secondary definition D2 (pre-registered): the re-pooled and full-precision values print differently at 2 decimals in
1,501 of 7,533 defined MAs (19.9%; OR scale for binary: 1,494 of 6,687, 22.3%) (`results/d2_display_agreement.csv`).

## Defect and fix (local branch f1000/p48-reprofloor, not pushed)

`precision_floor._pool_fixed_effect` replaced every variance that was not > 0 by machine epsilon. A missing variance
(NaN) is "not > 0", so a study with a missing SD or SE received weight 1/eps and the pooled value became that study's
own effect; a missing effect made the pooled value NaN, which `classifier.py` counts as a failure. Failing test f8baa85
(3 of 5 new tests fail on 753ae47); fix 782a573: studies with a missing effect or variance are omitted, vi = Inf has
weight 0, and any vi <= 0 makes the pool undefined (metafor refuses such a fit). `app/fix.patch` is the diff.

Variance 0 (for example an SE that rounds to 0.00) is a design choice: `app/fixed` follows metafor (pool undefined,
counted as failure, 12 focus MAs); `app/fixed_eps` keeps the original near-infinite-weight limit for vi <= 0 and is
reported, not gated (742 failures, 9.8%; its G1 shortfall is exactly the rows where metafor refuses).

## Other findings

- The two "14.3%" figures are one number: at scenario B the adaptive threshold (0.5 x 10^-2) equals the fixed 0.005.
- The text says "> 0.005"; the code uses ">=" (no exact ties occur; 6 rows lie within 1e-9 of a threshold).
- Framing: the corpus holds no pooled Cochrane estimate, so nothing here compares a re-computed value with the precision
  Cochrane printed. The analysis is a rounding simulation of the inputs. Binary MAs are always pooled as log odds ratio
  and continuous MAs as mean difference, whatever measure the review used; "forest-plot extraction" rounds log OR and its
  SE to 2 dp, whereas forest plots print ratios and confidence limits on the natural scale.
- R's `round(x, d)` differs from the app's numpy rounding for 964 of 1,041,016 rounded inputs (descriptive; the oracle
  uses the app's definition).
- `__init__.py` says 6,229 MAs (the 501-review corpus); the source LICENSE names "Mahmood Arai".

## Unit B: Cochrane comparison x analysis (PREREG A4, post hoc)

The pre-registered unit (the app's) is one review file x `Analysis.number`. In Pairwise70 `Analysis.number` restarts
within each Cochrane comparison, so 3,844 of the 7,545 groups merge rows of more than one comparison
(`results_unitB/a4_ngrp.csv`). Amendment A4, made after the results above had been seen, changes the unit to review file
x comparison x analysis, in the app's loader and the oracle alike: 21,288 MAs, 170,304 rows.

| gate (unit B) | original app (753ae47) | fixed app (782a573) | variant fixed_eps |
|---|---|---|---|
| G1 app vs metafor, pre-registered exact booleans | 1,360,060 / 1,362,432 | 1,362,408 / 1,362,432 | 1,360,372 / 1,362,432 |
| G1 with post-hoc threshold-tie rule (PREREG A3) | 1,360,084 / 1,362,432 | **1,362,432 / 1,362,432** | 1,360,396 / 1,362,432 |

Headline (scenario B, adaptive): original app 1,338 of 21,288 (6.3%); metafor oracle and fixed app 1,360 (6.4%; Wilson
6.07-6.73), of which 31 undefined; variant 1,331 (6.3%). Oracle self-checks 735,162 / 735,162; planted defects 4 / 4
rejected. On the 3,701 groups that hold one comparison, all 29,608 rows of the oracle and of each app capture are
identical under both units (`results_unitB/a4_control.csv`). The original app's 10 undefined pooled values on unit B each
have a study row with an arm size <= 0 or events > arm size (`results_unitB/a4_undefined_original.csv`); 370 of its 371
undefined values on the pre-registered unit lie in groups that merge comparisons (`results_unitB/a4_371.csv`).

## Overlap to declare

- "One corpus, six lenses: how much of a Cochrane conclusion survives analyst choices, bias methods, and computational
  re-execution", Zaki Khan, Synthesis 2(4), 23 Jun 2026, synthesis-medicine.org/index.php/journal/article/view/169
  (same corpus; that article re-executes analyses, this one asks about reporting precision).
- "Modern random-effects methods change the significance judgement of Cochrane pairwise meta-analyses in 8.2% of cases",
  Mahmood Ahmad, Synthesis 2(4), 20 Jun 2026: it already uses this repository's atlas.csv reproducibility flag.

## Limits

- Pairwise70 is Cochrane-derived and its licence for redistribution is unsettled: no input data, per-study values or
  captured outputs are committed (hashes only). Failure lists contain pooled values for the named rows only.
- No worked example: no dataset with a confirmed CC BY licence was identified, and none may come from Pairwise70.
- Fixed-effect pooling only, as in the source; no random-effects analysis.

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration (3 Nov) and amendments A1, A2 (before any result), A3 and A4 (post hoc) |
| app/original, app/fixed, app/fixed_eps | source snapshots incl. the 3 MetaAudit files; `app/SOURCE_SHA256`; `app/fix.patch`; `app/a4_loader.patch` (A4, applied to the 3 `metaaudit/loader.py`) |
| analysis/ | the four A4 analyses (unit B) |
| corpus/ | fetch script and 595 input hashes (no data) |
| harness/run_app.py | runs the app's own CLI and dashboard renderer |
| R/ | `common.R`, `oracle.R`, `compare.R`, `validate.R` |
| captured/SHA256SUMS, captured/SHA256SUMS_unitB | hashes of the app captures and the oracle table (unit A, unit B) |
| results/ | G1 summaries and failure lists per app, G2 provenance, headlines, D2, self-checks, planted, gate counts |
| results_unitB/ | the same for unit B (no G2), plus the A4 analysis counts `a4_*.csv` |
| expected/paper_values.json, expected/paper_values_unitB.json | every number for the paper with its source file (unit A, unit B) |
| MANIFEST.sha256, verify_archive.py | inventory and its checker |
