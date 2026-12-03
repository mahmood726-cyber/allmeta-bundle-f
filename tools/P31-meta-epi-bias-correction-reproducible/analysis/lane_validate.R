# One-command validation of the meta-epidemiology pipeline.
#   Rscript --no-environ validate.R [--fixed] [--snap DIR] [--run DIR] [--plant P1|P2|P3] [--out DIR]
# Without --run, the pipeline is re-run from --snap into a fresh directory first.
# Original mode (default, snapshot b84f90a): gate = A + C + C2.
# Fixed mode (--fixed, snapshot 0ca6f4f): gate = A' + C (corrected Gibbs) + C2 + C-power + C3 (PREREG amendment 2).
# Prints "N/N checks passed" and the ledger-B summary. Exit status 1 if the gate fails.
here <- local({ a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grep("^--file=", a)]); dirname(normalizePath(f)) })
args <- commandArgs(trailingOnly = TRUE)
opt <- function(name, default = NULL) { i <- match(paste0("--", name), args); if (is.na(i)) default else args[i + 1] }
fixed <- "--fixed" %in% args
mode  <- if (fixed) "fixed" else "original"
snap  <- normalizePath(opt("snap", file.path(here, "..", "snap", if (fixed) "0ca6f4f" else "b84f90a")), mustWork = TRUE)
plant <- opt("plant", "none")
outd  <- opt("out", file.path(here, "..", "runs", paste0("validate_", mode, "_", plant)))

need <- c(R = "4.6.0", metafor = "5.2.1")
if (paste(R.version$major, R.version$minor, sep = ".") != need[["R"]]) stop("FAIL-CLOSED: R version ", R.version.string)
if (as.character(packageVersion("metafor")) != need[["metafor"]]) stop("FAIL-CLOSED: metafor ", packageVersion("metafor"))
corpus <- file.path(snap, "data/processed/EXPANDED_DATASET_300_COMPARISONS.rds")
CORPUS_SHA <- "fa074f7c0f4a822cbe60e94587fe2bf94fd3f8996f8c6d74cc99fd3117890fae"
sha <- if (exists("sha256sum", envir = asNamespace("tools"))) unname(tools::sha256sum(corpus)) else
  sub("^\\\\", "", strsplit(system2("sha256sum", shQuote(corpus), stdout = TRUE), " ")[[1]][1])
if (tolower(sha) != CORPUS_SHA) stop("FAIL-CLOSED: corpus sha256 ", sha)

suppressPackageStartupMessages(library(metafor))
for (f in c("compare_lib.R", "oracle.R", "oracle_fixed.R", "validate_core.R")) source(file.path(here, f))

run <- opt("run")
if (is.null(run)) {
  run <- file.path(outd, "run")
  st <- system2(file.path(R.home("bin"), "Rscript"), c("--no-environ", shQuote(file.path(here, "run_pipeline.R")), shQuote(snap), shQuote(run)))
  if (st != 0) stop("pipeline run failed")
}
got <- load_run(run); ref <- load_committed(snap)
rows <- real_rows(corpus)
if (plant == "P3") rows$ror_log[1] <- rows$ror_log[1] + 1e-6           # planted input defect (oracle side)
y <- rows$ror_log; v <- rows$ror_se^2

A <- checks_A(ref, got)
if (fixed) {                                                            # A': leaves the fixes do not touch
  A <- A[!grepl("^b\\$|^e\\$power_analysis|^e\\$sample_size\\$power_10pct|comparison_table\\$Method|^cmp\\$Method|^s\\$selection_models|^s\\$recommended_methods",
                A$path), ]
  A$block <- "A'"
}
orc <- oracle(y, rows$ror_se, rows$discordance_index, rows$concordant, rows$pooled_log_or_RCT, rows$pooled_log_or_Observational)
if (fixed) { gf <- gibbs_fixed(y, v); orc[names(gf)] <- gf }
pv <- pipeline_values(got)
if (plant == "P1") pv[["re_QE"]] <- pv[["re_QE"]] * (1 + 1e-8)            # planted 1e-8 relative perturbation (Q; PREREG amendment 3)
C <- checks_C(orc, pv)
C2 <- checks_C2(orc, tight_values(rows))
AC <- rbind(A, C, C2)
if (fixed) {
  pw <- power_fixed(rows$ror_se)
  CP <- do.call(rbind, lapply(seq_along(pw), function(i) {
    x <- cmp_leaf(names(pw)[i], pw[[i]], got$e$power_analysis$Power[i], 0); x$block <- "C-power"; x }))
  sm <- got$s$selection_models; sm <- sm[grepl("^stepfun", names(sm))]
  C3 <- do.call(rbind, lapply(names(sm), function(nm) {
    m <- sm[[nm]]; o <- selmodel_step(y, v, m$steps)
    got3 <- c(est = m$estimate, tau2 = m$tau2, setNames(m$delta[-1], paste0("delta", 1 + seq_along(m$delta[-1]))))
    do.call(rbind, lapply(names(got3), function(q) {
      x <- cmp_leaf(paste0(nm, ":", q), o[[q]], got3[[q]], 1e-4); x$block <- "C3"; x }))
  }))
  qp <- quad_posterior(y, v)
  stat_ok <- abs(got$b$posterior_mean - qp[["quad_mu"]]) < 0.01 && abs(got$b$tau_mean - qp[["quad_tau"]]) < 0.02
  cat(sprintf("Statistical check (not in N/N): Gibbs mu %.4f vs quadrature %.4f; tau %.4f vs %.4f -> %s\n",
              got$b$posterior_mean, qp[["quad_mu"]], got$b$tau_mean, qp[["quad_tau"]], if (stat_ok) "OK" else "FAIL"))
  AC <- rbind(AC, CP, C3)
}
if (plant == "P2") AC <- AC[!grepl("^hk_", AC$path), ]                     # planted: drop the Hartung-Knapp configuration

pin <- read.csv(file.path(here, "pinned_counts.csv"))
pin <- pin[pin$mode == mode, ]
blocks <- unique(c(pin$block, AC$block))
count_ok <- TRUE
for (bk in blocks) {
  n <- sum(AC$block == bk); p <- sum(AC$pass[AC$block == bk]); want <- pin$n[pin$block == bk]
  if (length(want) != 1 || want != n) count_ok <- FALSE
  cat(sprintf("Block %-8s %6d/%-6d passed (pinned %s)\n", bk, p, n, if (length(want)) want else "none"))
}
cat("Pinned counts:", if (count_ok) "match" else "MISMATCH", "\n")
ledger <- read.csv(file.path(here, "ledger_reported.csv"), stringsAsFactors = FALSE)
B <- checks_B(ledger, derive_keys(got, rows), nrow(readRDS(corpus)))
cat("Ledger B (manuscript numbers vs this run):", paste(names(table(B$status)), table(B$status), sep = " ", collapse = "; "), "\n")
dir.create(outd, showWarnings = FALSE, recursive = TRUE)
write.csv(AC, file.path(outd, "checks.csv"), row.names = FALSE)
write.csv(B, file.path(outd, "ledger_B.csv"), row.names = FALSE)
npass <- sum(AC$pass)
gate <- npass == nrow(AC) && count_ok && (!fixed || stat_ok)
cat(sprintf("[%s] %d/%d checks passed -> GATE %s\n", mode, npass, nrow(AC), if (gate) "PASS" else "FAIL"))
if (!gate) { print(head(AC[!AC$pass, c("path", "ref", "got", "diff", "tol")], 30)); quit(status = 1) }
