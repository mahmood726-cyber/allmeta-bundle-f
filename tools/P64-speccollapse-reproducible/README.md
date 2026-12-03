# speccollapse-reproducible

Validation archive for the summary of a specification curve: the naive inverse-variance pool of the specifications versus
the weighted-likelihood interval (a uniform mixture of scaled t components, one per specification). Three implementations
are scored:

- **A** allmeta `spec-collapse/` web page with `shared/ma-core.js`, `shared/trimfill.js`, `shared/spec-collapse.js`
  (original commit 93870dbcf0aa25e478868f9526d2cc7ed3c01be2; corrected commit 9e885eccce5e5e035fafa78e43872aff492edb63,
  local branch `f1000/p64-speccollapse`, not pushed).
- **B** spec-collapse-atlas `index.html` web page, inline engine (original commit 525a5f2392854aaf3511e474d218c8f6b24f45bd;
  corrected commit b14255c01da8d4c8e53cdb1b3d8d0fe847118416, same branch name, not pushed).
- **C** spec-collapse-atlas Python engine, `spec_collapse/engine.py` + `aggregators.py` (same commits as B).

## One command

    Rscript --no-environ R/validate.R              # rebuilds corpus and R reference (about 15 min), scores every capture,
                                                   # planted defects, simulations, expected/paper_values.json
    Rscript --no-environ R/validate.R --recapture  # also re-runs the Node and Python captures and requires identical output

Exit status 0 = GATE PASS. Version checks fail closed (R 4.6.0, metafor 5.2.1, metadat 1.6.0, jsonlite 2.0.0); packages are
read from the R library or from the folder named in `P64_RLIB`. Node.js 24 and Python 3.13 (scipy 1.17.1, numpy 2.4.4) run the
captures; `P64_PYTHON` names the interpreter. Peak memory: R oracle 375 MB, Node simulation 260 MB, Python 122 MB.

## Result

Deterministic gate (checks passed / checks; tolerances in PREREG section 1):

| engine | original, pre-registered | fixed, pre-registered | fixed, A4 (post hoc, one tie dataset removed) |
|---|---|---|---|
| A allmeta page | 30,381 / 31,262 | 31,262 / 31,262 | 31,262 / 31,262 |
| B atlas page | 16,471 / 30,950 | 30,920 / 30,950 | 30,796 / 30,796 |
| C atlas Python | 20,684 / 30,950 | 30,920 / 30,950 | 30,796 / 30,796 |

Largest normalised difference on the fixed engines, excluding the tie dataset: A 5.9e-10, B and C 2.5e-9 (REML, tolerance
1e-7; see PREREG). Oracle self-checks 23,212 of 23,212 (22,824 in the first run, before the A3 script correction); metafor failed
and `fill_r` took over 9 times. Planted defects 4 of 4 rejected (PD1 1 new failing check, PD2 154, PD3 5, PD4 1).

Simulation, final engines (`results/mc_a_checks.csv`, `results/mc_b_table.csv`):

- Known answer, MC-A (R = 10,000, MC SE 0.0015 to 0.0045): identical copies, naive coverage 0.2601 (exact 0.2561), WL 0.9787
  (exact 0.9763); correlated subsets, naive 0.2829 (exact 0.2800), WL 0.9935. All three engines agree to the count.
- Full multiverse, MC-B (9 scenarios, R = 2,000, MC SE at most 0.0101 for the naive pool and 0.0056 for WL at these
  coverages; 3 SE0 = 0.0146):

| scenario | naive coverage | WL coverage, A | WL coverage, B and C | single REML+HKSJ |
|---|---|---|---|---|
| range over 9 | 0.1745-0.286 | 0.946-0.9975 | 0.934-0.999 | 0.9475-0.9975 |

- H1 (naive coverage <= 0.9354): 9 of 9 on every engine.
- H2 (WL coverage >= 0.9354): A 9 of 9; B and C 8 of 9 (k = 10, tau2 = 0.10: 0.934).
- H3 (WL coverage within 0.9354 to 0.9646): A 5 of 9; B and C 3 of 9. The misses are over-coverage, up to 0.999 at
  k = 5, tau2 = 0, except the one under-coverage above.
- The single pre-specified analysis (REML + HKSJ, all studies, no trim-and-fill) has coverage 0.9475-0.9975 with mean width at or below WL
  in 9 of 9 scenarios on A and 8 of 9 on B and C; WL is not shown to improve on it. WL corrects the naive pool; it does not beat one sensible analysis. Its coverage also
  depends on the grid: the atlas grid's "drop the 2 most extreme studies" branches give the lower values.

Worked example (W1, 28 hydroxychloroquine trials, log odds ratio, atlas grid, fixed engine = oracle): 0 of 36 specifications are
significant, yet the naive pool gives 0.089 (0.068 to 0.110), "robust"; WL gives 0.089 (-0.045 to 0.223), "fragile". The allmeta
grid gives 0.088 (0.067 to 0.109) and 0.088 (-0.046 to 0.222) with the same verdicts. OR scale, atlas grid: 1.09 (1.07 to 1.12) and 1.09 (0.96 to 1.25).

## Defects found and corrected

1. D1 (B): `tCrit()` was a 3-decimal lookup with step interpolation, so every HKSJ interval differed from t_{k-1} (0.027 in the
   quantile at df = 11).
2. D2 (B, C): trim-and-fill was not metafor's algorithm: side by majority sign, k0 and reflection about the filled-set estimate.
   B also kept the old 2k+1 denominator. Two repository tests pinned the old output and were rewritten to metafor's values.
3. D3 (B): WL bounds were clamped to a 9-sd bracket; with t_1 components (k = 2) the quantile is beyond it.
4. D4 (A): the trim-and-fill side came from the fixed-effect slope; metafor uses a regression with the same tau2 estimator. The
   signs differ on 26 of 203 datasets. `shared/trimfill.js` is used by other allmeta pages, which were not re-validated.

The aggregators themselves (naive pool, WL mixture) had no defect apart from D3: every failure traces to the specifications fed
into them.


Fresh copy: `git archive` of commit d03cb164978a4812ffdacb7143290bdbc3af2e60 outside the lane, `R/validate.R --recapture`, exit
status 0, log in `results/fresh_copy_validate.log` (its first line prints the copy's commit). "GATE PASS" there means the
amended count for B and C (A4); the pre-registered count for B and C is 30,920 of 30,950 and is not N/N.

## Scope against "#169" and earlier reports

- The string "#169" occurs in no spec-collapse-atlas, MultiverseMA or allmeta spec-collapse file. Workbook entry [169/1873] is
  WorldIPD-private, unrelated. The P48 archive names Synthesis 2(4), article view/169, Zaki Khan, "One corpus, six lenses",
  23 Jun 2026, on the same corpus; that text is in no organisation repository and was not read here, so what it covers is
  known only from its title and the P48 note.
- Reported elsewhere and not re-validated here: fragility-atlas (workbook/E156 #60: per-review multiverse fragility against a DL
  reference, Pairwise70), MultiverseMA (#119: browser specification curve and concordance).
- This archive adds only the summary of the curve: why the inverse-variance pool of specifications fails, and what the mixture
  interval does and does not restore.
- Claims in the repositories that this archive does not support: page summary and E156-PROTOCOL.md and workbook entry 1874 say
  260 of 473 where `data/corpus_summary.json` says 259; the GitHub description says 40.8%; WL coverage "0.94-0.99" (measured
  here 0.934-0.999 on that grid); "JS and Python bit-for-bit" (false before D1); `shared/spec-collapse.js` header "validated vs
  metafor across 473 Cochrane reviews" (the aggregator has no metafor counterpart).

## Layout

| path | content |
|---|---|
| PREREG.md | pre-registration and amendments A1-A4 (A1, A2 before any result; A3, A4 post hoc) |
| app/original, app/fixed, app/fix-*.patch | snapshots and diffs; hashes of the snapshots in SOURCE_SHA256 |
| corpus/ | `corpus.json` (23 datasets), `mc_a.json`, `mc_b.json` (simulated data), built by R/build_corpus.R |
| harness/ | `page.cjs` (loads a page's own scripts in a Node vm), `run_app.cjs`, `run_python.py` |
| R/ | `build_corpus.R`, `oracle.R`, `compare.R`, `validate.R`, `common.R`, `score_dev.R` (scoring only) |
| refs/oracle.json | R reference |
| captured/ | engine outputs, original and fixed |
| results/ | failure lists, summaries by quantity with maximum normalised difference, simulation tables, oracle self-checks |
| expected/paper_values.json | every number used in the paper, recomputed by validate.R |
| MANIFEST.sha256, verify_archive.py | inventory and its checker |

## Oracle

metafor 5.2.1 `rma()` for each specification (DL, REML, PM; Wald with z; floored Hartung-Knapp = `test = "adhoc"`),
`trimfill(estimator = "L0")` with the default side rule, a closed form for the naive pool and `uniroot` on the t-mixture CDF for
the weighted-likelihood bounds. Outlier subsets are R re-implementations of each page's own documented rule (scored as a
specification check). Where `metafor::trimfill` errors (Fisher scoring on trimmed REML subsets, PREREG A2) `fill_r`, the same
algorithm written out in R with REML by the root of the score, takes over; it equals metafor wherever metafor works.

## Limits

- Scope is the summary of a specification curve and the engines producing that curve. The 473-review headline of
  spec-collapse-atlas (259 of 473, `data/corpus_summary.json`) was NOT re-run: Pairwise70 is Cochrane-derived with an unsettled
  licence and the loader needs a package that is not installed here. That headline comes from the pre-fix engine, and the
  trim-and-fill correction touches 18 of its 36 specifications, so it is unverified against the corrected engine.
- The page's embedded corpus summary (260 of 473) is older still. It was left as it is because only a corpus re-run can replace it.
- Tie in L0 ranks: when two residuals are equal and opposite the rank order, and so k0, depends on the last bit of the pooled
  estimate, in metafor as well as here (PREREG A4).
- metafor errors on equal sampling variances (side undefined); the corrected engines then use side "left".
- Simulation: nine scenarios, mu = 0, normal random effects, known within-study variances, no selection process, so
  trim-and-fill has nothing to correct. Coverage says nothing about publication bias.
- The allmeta page refuses k < 3 in its `run()`; C1 (k = 2) reaches engine A through `analyze()` directly.
- `ALLMETA` and `ATLAS` have different grids (outlier rules), so their intervals on one dataset differ by design.
- Vendored copies of `spec-collapse.js` in other repositories of the organisation were not checked.

## Licences

Archive tooling: MIT (LICENSE). Worked example: Axfors C et al. Nat Commun 2021;12:2349, doi:10.1038/s41467-021-22446-z,
CC BY 4.0 (stated on the PMC8050319 article page, read 3 Nov 2026), through dat.axfors2021 in metadat 1.6.0; the log odds
ratios in `corpus/corpus.json` are derived values (changes: escalc on the published counts, hydroxychloroquine rows only).
Other built-in datasets are the values embedded in the pages; constructed and simulated data are generated by R/build_corpus.R.

Cite the validated sources via <ATLAS_RELEASE> (<ATLAS_RELEASE_DOI>) and <ALLMETA_RELEASE> (<ALLMETA_RELEASE_DOI>).
