# How often do browser re-implementations of meta-analysis methods disagree with R, and how?: validation archive (bundle F)

This repository holds the material that the flagship paper F of the allmeta series adds on top of the nine bundle archives B1-B9. F re-uses the archived validations of the whole series; those archives are not copied here. This repository contains only the archives of the papers folded into F (P31, P44, P64) and the P48 rounding-floor archive, whose data F uses. Each is included unchanged, as the file tree of one pinned commit of its own repository.

Intended repository: https://github.com/mahmood726-cyber/allmeta-bundle-f. The archive DOI is added by Zenodo when this repository is released; it is not written here.

## Contents

| Paper | Tool | Folder | Pinned commit | Per-tool archive DOI | Status |
|---|---|---|---|---|---|
| P31 | Re-running a meta-epidemiological bias-correction pipeline in R: exact reproduction, four code defects and a changed conclusion | `tools/P31-meta-epi-bias-correction-reproducible/` | `8917e341e8` | none | included; per-tool DOI pending (no release) |
| P44 | The prediction gap: how often significant Cochrane meta-analyses have prediction intervals spanning no effect, and how the answer depends on the formula | `tools/P44-prediction-gap-reproducible/` | `408eaf259b` | none | included; never published, no DOI; source release placeholders unfilled |
| P48 | Sensitivity of recomputed fixed-effect pooled estimates to rounding of study-level data in 21,288 Cochrane analyses: a check of a rounding-floor tool against metafor (data folded into F) | `tools/P48-repro-floor-reproducible/` | `3dd0a2d5b5` (v1.1.0 (local tag)) | none | included (duplicate of the B8 folder); never published, no DOI |
| P64 | Pooling a specification curve naively manufactures false robustness: a simulation check of a mixture correction | `tools/P64-speccollapse-reproducible/` | `834234a8b5` | none | included; never published, no DOI; release placeholders unfilled |

Papers of this bundle that are not included, with the reason, are listed in `EXCLUDED.md`.
`SOURCES.json` records, for each folder: the source repository, the full commit sha and its git tree sha, the file count,
the per-tool archive DOI (where one exists), the allmeta release that the tool archive cites, and the result of the tool
archive's own verifier as run on the extracted folder before this bundle was committed.

## Related bundle archives (not copied here)

F draws on every validation archive of the series. Those are released as the bundle archives below, each with its own DOI once released (DOI pending for all, 3 Dec 2026):

| Bundle | Intended repository |
|---|---|
| B1 | https://github.com/mahmood726-cyber/allmeta-bundle-b1 |
| B2 | https://github.com/mahmood726-cyber/allmeta-bundle-b2 |
| B3 | https://github.com/mahmood726-cyber/allmeta-bundle-b3 |
| B4 | https://github.com/mahmood726-cyber/allmeta-bundle-b4 |
| B5 | https://github.com/mahmood726-cyber/allmeta-bundle-b5 |
| B6 | https://github.com/mahmood726-cyber/allmeta-bundle-b6 |
| B7 | https://github.com/mahmood726-cyber/allmeta-bundle-b7 |
| B8 | https://github.com/mahmood726-cyber/allmeta-bundle-b8 |
| B9 | https://github.com/mahmood726-cyber/allmeta-bundle-b9 |

The P48 folder here is byte-identical to tools/P48-repro-floor-reproducible/ in allmeta-bundle-b8 (same commit 3dd0a2d and tree).

## Not yet archived

F's own analysis material (the pre-registered fault-coding scheme, the two-coder fault classification with kappa, the per-check and per-configuration rates, and the analysis code) does not exist yet; F is a wave 3 paper and its inputs are working tables only. P66 (the allmeta framework description, folded into F) has no archive of its own: its evidence is the parity ledger inside the allmeta repository at release v1.10.0 (DOI 10.5281/zenodo.24515927). See EXCLUDED.md.

## How to verify

    python verify_bundle.py

This needs Python 3 only. It re-hashes every file against `MANIFEST.sha256`, reports missing or extra files, and
recomputes the git tree hash of each `tools/` folder, which must equal the tree of the pinned commit in `SOURCES.json`.
It exits with status 1 on any problem.

Each tool folder also has its own verifier and, for the full re-run, its own R/Python/Node requirements; see the README
inside that folder. The command and result recorded for each one are in `SOURCES.json` under `verifier`.

## Licence

Every included tool archive has an MIT LICENSE file for its own tooling, so this bundle is released under MIT. Data or third-party code inside a tool folder keeps the terms stated in that folder. Each folder under `tools/` keeps its own licence and its own citation file.
The bundle files themselves (README.md, SOURCES.json, EXCLUDED.md, verify_bundle.py, MANIFEST.sha256) are under the MIT licence in `LICENSE`.
