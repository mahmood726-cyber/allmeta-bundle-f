# Rscript --no-environ validate.R        (from the archive root; R 4.6.0 + metafor 5.2.1 + dplyr; no network)
# 1. fail-closed version and corpus checks; 2. clean re-run of the ORIGINAL pipeline (app/original, commit b84f90a)
# and its checks; 3. three planted defects, each of which must FAIL; 4. clean re-run of the FIXED pipeline (app/fixed,
# commit 0ca6f4f) and its checks; 5. the manuscript-number ledger. Counts must equal expected/paper_values.csv.
# A pre-existing .validate-work/ is refused so that stale results cannot pass. Exit status 1 on any failure.
t0 <- Sys.time()
root <- local({ a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grep("^--file=", a)]); dirname(normalizePath(f)) })
work <- file.path(root, ".validate-work")
if (dir.exists(work)) stop("FAIL-CLOSED: ", work, " exists; remove it to run a fresh validation")

need <- c(R = "4.6.0", metafor = "5.2.1", dplyr = "1.2.1")
cat("R:", R.version.string, "\nlibPaths:", paste(.libPaths(), collapse = "; "), "\n")
if (paste(R.version$major, R.version$minor, sep = ".") != need[["R"]]) stop("FAIL-CLOSED: R ", R.version.string, " != ", need[["R"]])
for (p in c("metafor", "dplyr")) {
  v <- as.character(packageVersion(p)); cat(p, v, "\n")
  if (v != need[[p]]) stop("FAIL-CLOSED: ", p, " ", v, " != ", need[[p]])
}
for (p in c("brms", "rstan")) if (requireNamespace(p, quietly = TRUE)) stop("FAIL-CLOSED: ", p, " installed (the Gibbs branch would not run)")
CORPUS_SHA <- "fa074f7c0f4a822cbe60e94587fe2bf94fd3f8996f8c6d74cc99fd3117890fae"
for (s in c("original", "fixed")) {
  f <- file.path(root, "app", s, "data/processed/EXPANDED_DATASET_300_COMPARISONS.rds")
  if (tolower(unname(tools::sha256sum(f))) != CORPUS_SHA) stop("FAIL-CLOSED: corpus sha256 differs in app/", s)
}
cat("corpus sha256", CORPUS_SHA, "OK (both snapshots)\n")

suppressPackageStartupMessages(library(metafor))
an <- file.path(root, "analysis")
for (f in c("compare_lib.R", "oracle.R", "oracle_fixed.R", "validate_core.R", "validate_mode.R")) source(file.path(an, f))
pin <- read.csv(file.path(an, "pinned_counts.csv"), stringsAsFactors = FALSE)
expd <- read.csv(file.path(root, "expected/paper_values.csv"), stringsAsFactors = FALSE)
E <- setNames(expd$value, expd$name)
ledger_csv <- file.path(an, "ledger_reported.csv")
dir.create(work)
ok_all <- TRUE
fail <- function(...) { cat("FAIL:", ..., "\n"); ok_all <<- FALSE }

runpipe <- function(snap, out) {
  st <- system2(file.path(R.home("bin"), "Rscript"), c("--no-environ", shQuote(file.path(an, "run_pipeline.R")), shQuote(snap), shQuote(out)))
  if (st != 0) stop("pipeline run failed: ", snap)
}
res <- list()
for (mode in c("original", "fixed")) {
  snap <- file.path(root, "app", mode); run <- file.path(work, mode, "run")
  cat("\n== ", mode, " pipeline: clean re-run ==\n", sep = ""); runpipe(snap, run)
  r <- validate_mode(mode, snap, run, "none", file.path(work, mode), pin, ledger_csv); res[[mode]] <- r
  cat(sprintf("%s pipeline: %d/%d checks passed -> %s\n", mode, r$npass, r$n, if (r$gate) "GATE PASS" else "GATE FAIL"))
  if (!r$gate) { print(head(r$failures, 20)); fail(mode, "gate") }
  if (r$npass != E[[paste0(mode, "_passed")]] || r$n != E[[paste0(mode, "_checks")]]) fail(mode, "counts differ from expected/paper_values.csv")
  for (pl in c("P1", "P2", "P3")) {
    cat("-- planted defect ", pl, " (must FAIL)\n", sep = "")
    q <- validate_mode(mode, snap, run, pl, file.path(work, paste0(mode, "_", pl)), pin, ledger_csv)
    cat(sprintf("   %s %s: %d/%d -> %s\n", mode, pl, q$npass, q$n, if (q$gate) "GATE PASS (WRONG)" else "GATE FAIL (expected)"))
    if (q$gate) fail(mode, pl, "planted defect was not detected")
  }
}
B <- res$original$B
tb <- table(factor(B$status, levels = c("REPRODUCED", "NOT REPRODUCED", "NO SOURCE")))
cat(sprintf("\nLedger B, %d stated numbers vs original re-run: reproduced %d, not reproduced %d, no source %d; %d reproduced numbers come from a defective or mislabelled step\n",
            nrow(B), tb[[1]], tb[[2]], tb[[3]], sum(B$status == "REPRODUCED" & B$defect != "")))
for (k in c("REPRODUCED", "NOT REPRODUCED", "NO SOURCE"))
  if (tb[[k]] != E[[paste0("ledger_", gsub(" ", "_", tolower(k)))]]) fail("ledger count", k)
cat(sprintf("Runtime: %.0f seconds\n", as.numeric(difftime(Sys.time(), t0, units = "secs"))))
cat(sprintf("Original pipeline (b84f90a): %d/%d checks passed\n", res$original$npass, res$original$n))
cat(sprintf("Fixed pipeline (0ca6f4f):    %d/%d checks passed\n", res$fixed$npass, res$fixed$n))
if (!ok_all) { cat("VALIDATION FAILED\n"); quit(status = 1) }
cat("VALIDATION PASSED (all counts match expected/paper_values.csv; 6/6 planted defects rejected)\n")
