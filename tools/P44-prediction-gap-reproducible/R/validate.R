# One-command gate:  Rscript --no-environ R/validate.R   (run from the archive root)
# 1 verifies the Pairwise70 inputs against corpus/inputs_*.sha256 (fetching them if absent); 2 re-runs the app captures
# (Python, the app's own modules) and requires them byte-identical to captured/SHA256SUMS; 3 builds the R oracle and its
# self-checks; 4 scores G1 (app vs its declared method) and G2 (app vs Handbook t_(k-1) PI) for the original app and,
# if present, the fixed app; 5 G3 provenance (committed outputs and manuscript numbers); 6 planted defects; 7 the
# pre-registered headline analyses; 8 compares every count and headline with expected/paper_values.json.
# Exit 0 = GATE PASS. Options: --write-sums (rewrite captured/SHA256SUMS).
source("R/common.R"); source("R/oracle.R"); source("R/compare.R"); source("R/analysis.R")
suppressPackageStartupMessages({ library(jsonlite); library(metafor) })
check_versions(); options(width = 220)
args <- commandArgs(TRUE); status <- 0L; fail <- function(...) { cat("FAIL:", ..., "\n"); status <<- 1L }
py <- Sys.getenv("P44_PYTHON", if (.Platform$OS.type == "windows") "../venv/Scripts/python.exe" else "../venv/bin/python")
if (!file.exists(py)) stop("python not found: set P44_PYTHON (Python 3.13.13 with numpy 2.5.4, scipy 1.18.1, pandas 3.1.0, pyreadr 0.5.9)")
py <- normalizePath(py, winslash = "/")
run <- function(...) { rc <- system2(py, c("-I", ...)); if (rc != 0) fail("command", paste(...)); rc }
sha_file <- function(f) system2(py, c("-I", "-c", shQuote("import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],'rb').read()).hexdigest())"), f), stdout = TRUE)
for (d in c("work", "results", "captured")) dir.create(d, showWarnings = FALSE)
has_fixed <- dir.exists("app/fixed")

## 1 corpus
clone <- Sys.getenv("P44_PW70_CLONE", "")
if (run("corpus/fetch_corpus.py", if (nzchar(clone)) c("--clone", clone)) != 0) stop("corpus verification failed")

## 2 captures and app main() runs
caps <- c("capture app/original corpus/data501 work/cap_original_501.json", "capture app/original corpus/data595 work/cap_original_595.json",
          "capture app/h0_61c7cc3 corpus/data501 work/cap_h0_501.json")
mains <- c("app/original corpus/data501 work/main_original_501", "app/original corpus/data595 work/main_original_595",
           "app/h0_61c7cc3 corpus/data501 work/main_h0_501")
if (has_fixed) { caps <- c(caps, "capture app/fixed corpus/data501 work/cap_fixed_501.json", "capture app/fixed corpus/data595 work/cap_fixed_595.json")
                 mains <- c(mains, "app/fixed corpus/data501 work/main_fixed_501", "app/fixed corpus/data595 work/main_fixed_595") }
for (cc in caps) run(c("harness/run_app.py", strsplit(cc, " ")[[1]]))
for (mm in mains) { unlink(strsplit(mm, " ")[[1]][3], recursive = TRUE); run(c("harness/run_app.py", "main", strsplit(mm, " ")[[1]])) }
capfiles <- sub(".* ", "", caps); sums <- vapply(capfiles, sha_file, "")
if ("--write-sums" %in% args) writeLines(sprintf("%s  %s", sums, capfiles), "captured/SHA256SUMS", sep = "\n") else {
  want <- read.table("captured/SHA256SUMS", col.names = c("sha", "file"), stringsAsFactors = FALSE)
  same <- setequal(want$file, capfiles) && identical(unname(sums[want$file]), want$sha)
  cat("captures byte-identical to captured/SHA256SUMS:", if (same) "yes" else "NO", "\n"); if (!same) status <- 1L
}
cap <- function(v, c) fromJSON(sprintf("work/cap_%s_%s.json", v, c), simplifyVector = FALSE)
msum <- function(v, c) fromJSON(sprintf("work/main_%s_%s/prediction_gap_summary.json", v, c), simplifyVector = FALSE)
mcsv <- function(v, c) read.csv(sprintf("work/main_%s_%s/prediction_gap_results.csv", v, c), stringsAsFactors = FALSE)

## 3 oracle
ref <- list("501" = oracle_corpus("corpus/data501"), "595" = oracle_corpus("corpus/data595"))
self <- rbind(transform(ref[["501"]]$self, corpus = "C501"), transform(ref[["595"]]$self, corpus = "C595"))
catsum <- function(ch) { ch$pass <- as.integer(ch$pass); ch$checks <- 1L
  aggregate(cbind(checks, passed = pass) ~ category, data = ch, FUN = sum) }
ss <- catsum(self); write.csv(ss, "results/oracle-selfchecks.csv", row.names = FALSE)
cat(sprintf("oracle self-checks (app-independent): %d/%d  [%s]\n", sum(self$pass), nrow(self),
            paste(sprintf("%s %d/%d", ss$category, ss$passed, ss$checks), collapse = ", ")))
if (!all(self$pass)) { status <- 1L; write.csv(self[!self$pass, ], "results/failures-selfchecks.csv", row.names = FALSE) }

## 4 G1 / G2 scoring
score <- function(v, rule1) {
  ch <- do.call(rbind, lapply(c("501", "595"), function(cz) rbind(
    transform(compare_capture(cap(v, cz), ref[[cz]], rule1, "G1"), corpus = paste0("C", cz)),
    transform(compare_summary(msum(v, cz), ref[[cz]], rule1, "G1_summary", paste0("C", cz)), corpus = paste0("C", cz)))))
  g2 <- do.call(rbind, lapply(c("501", "595"), function(cz)
    transform(compare_capture(cap(v, cz), ref[[cz]], "k1", "G2"), corpus = paste0("C", cz))))
  g2 <- g2[!grepl("_(kind|extract|fit)$", g2$category), ]           # G2 adds only the PI-dependent checks
  for (g in list(list("G1", ch), list("G2", g2))) {
    x <- g[[2]]; s <- catsum(x)
    write.csv(s, sprintf("results/summary-%s-%s.csv", g[[1]], v), row.names = FALSE)
    write.csv(x[!x$pass, ], sprintf("results/failures-%s-%s.csv", g[[1]], v), row.names = FALSE)
    cat(sprintf("%s %-8s %d/%d  [%s]  ties listed: %d\n", g[[1]], v, sum(x$pass), nrow(x),
                paste(sprintf("%s %d/%d", s$category, s$passed, s$checks), collapse = ", "), sum(x$tie)))
  }
  list(G1 = ch, G2 = g2)
}
orig <- score("original", "k2")
fixed <- if (has_fixed) score("fixed", "k1") else NULL
# provenance of the engine: 61c7cc3 capture identical to HEAD capture on C501
h0 <- cap("h0", "501"); h0$variant <- NULL; o5 <- cap("original", "501"); o5$variant <- NULL
eng_same <- identical(toJSON(h0$rows, digits = NA), toJSON(o5$rows, digits = NA))
cat("61c7cc3 engine capture identical to HEAD engine capture (C501):", eng_same, "\n"); if (!eng_same) status <- 1L

## 5 G3 provenance
e <- ck()
cmt <- list(c501 = fromJSON("app/committed/c61c7cc3/data/output/prediction_gap_summary.json", simplifyVector = FALSE),
            c595 = fromJSON("app/committed/head_323684a/data/output/prediction_gap_summary.json", simplifyVector = FALSE))
for (pr in list(c("501", "c501", "original"), c("501", "c501", "h0"), c("595", "c595", "original"))) {
  a <- summary_vec(msum(pr[3], pr[1])); r <- summary_vec(cmt[[pr[2]]])
  for (nm in names(r)) add(e, "G3_summary_fresh_vs_committed", paste0("C", pr[1], "/", pr[3]), nm, a[[nm]], r[[nm]])
}
g3 <- as_df(e)
csvc <- list("501" = read.csv("app/committed/c61c7cc3/data/output/prediction_gap_results.csv", stringsAsFactors = FALSE),
             "595" = read.csv("app/committed/head_323684a/data/output/prediction_gap_results.csv", stringsAsFactors = FALSE))
for (cz in c("501", "595")) {
  rl <- ref_list(ref[[cz]], "k2")
  g3 <- rbind(g3, compare_csv(csvc[[cz]], rl, "G3_committed_csv_vs_oracle", paste0("C", cz), "committed"),
              compare_csv(mcsv("original", cz), rl, "G3_fresh_csv_vs_oracle", paste0("C", cz), "fresh"))
}
# manuscript / E156 numbers vs the oracle (app's formula; figure-3 band rule)
osum <- list("501" = oracle_summary(ref[["501"]], "k2"), "595" = oracle_summary(ref[["595"]], "k2"))
bands <- list("501" = i2_bands(ref[["501"]], "C501"), "595" = i2_bands(ref[["595"]], "C595"))
bandpct <- function(cz, b) { x <- bands[[cz]]; x$pct[x$variant == "H_repo" & x$band == b] }
s5 <- osum[["501"]]; s9 <- osum[["595"]]
claims <- list(
  list("manuscript", "C501", "Pairwise70 reviews (files)", 501, length(ref[["501"]]$rows), 0),
  list("manuscript", "C501", "eligible reviews", 403, s5[["n_reviews"]], 0),
  list("manuscript", "C501", "significant (CI excludes null)", 189, s5[["n_significant"]], 0),
  list("manuscript", "C501", "false reassurance", 132, s5[["n_false_reassurance"]], 0),
  list("manuscript", "C501", "concordant significant", 57, s5[["CONCORDANT_SIG"]], 0),
  list("manuscript", "C501", "non-significant", 214, s5[["CONCORDANT_NS"]], 0),
  list("manuscript", "C501", "false reassurance % of significant", 69.8, s5[["pct_false_reassurance"]], 1),
  list("manuscript", "C501", "significant % of all", 46.9, 100 * s5[["n_significant"]] / s5[["n_reviews"]], 1),
  list("manuscript", "C501", "concordant significant % of all", 14.1, 100 * s5[["CONCORDANT_SIG"]] / s5[["n_reviews"]], 1),
  list("manuscript", "C501", "concordant significant % of significant", 30.2, 100 * s5[["CONCORDANT_SIG"]] / s5[["n_significant"]], 1),
  list("manuscript", "C501", "mean PI/CI ratio", 3.12, s5[["ratio_mean"]], 2),
  list("manuscript", "C501", "median PI/CI ratio", 2.62, s5[["ratio_median"]], 2),
  list("manuscript", "C501", "false reassurance % at I2 [0,25)", 42, bandpct("501", "[0,25)"), 0),
  list("manuscript", "C501", "false reassurance % at I2 [50,75)", 95, bandpct("501", "[50,75)"), 0),
  list("figure3 title", "C501", "false reassurance % at I2 [0,25) (title says 45%)", 45, bandpct("501", "[0,25)"), 0),
  list("E156 #136 body", "C595", "eligible reviews", 473, s9[["n_reviews"]], 0),
  list("E156 #136 body", "C595", "significant", 217, s9[["n_significant"]], 0),
  list("E156 #136 body", "C595", "false reassurance", 156, s9[["n_false_reassurance"]], 0),
  list("E156 #136 body", "C595", "false reassurance %", 71.9, s9[["pct_false_reassurance"]], 1),
  list("E156 #136 body", "C595", "mean PI/CI ratio", 3.14, s9[["ratio_mean"]], 2),
  list("E156 #136 body", "C595", "I2 > 50% (% of reviews)", 30.7, s9[["I2_pct_above_50"]], 1))
cl <- do.call(rbind, lapply(claims, function(x) data.frame(source = x[[1]], corpus = x[[2]], claim = x[[3]], stated = x[[4]],
  oracle = x[[5]], oracle_rounded = pyround(x[[5]], x[[6]]), match = abs(pyround(x[[5]], x[[6]]) - x[[4]]) < 1e-9, stringsAsFactors = FALSE)))
write.csv(cl, "results/claims_vs_oracle.csv", row.names = FALSE)
s3 <- catsum(g3); write.csv(s3, "results/summary-G3.csv", row.names = FALSE); write.csv(g3[!g3$pass, ], "results/failures-G3.csv", row.names = FALSE)
cat(sprintf("G3 provenance %d/%d  [%s]\n", sum(g3$pass), nrow(g3), paste(sprintf("%s %d/%d", s3$category, s3$passed, s3$checks), collapse = ", ")))
cat(sprintf("G3 stated numbers matching the oracle: %d/%d (see results/claims_vs_oracle.csv)\n", sum(cl$match), nrow(cl)))
if (!all(g3$pass)) status <- 1L

## 6 planted defects (on the original capture, G1)
base <- cap("original", "501"); j <- which(vapply(base$rows, function(r) r$kind == "eligible", TRUE))[1]
P1 <- base; P1$rows[[j]]$pi_hi <- P1$rows[[j]]$pi_hi * (1 + 1e-8)
P2 <- base; P2$rows[[j]] <- NULL
P3 <- base; r3 <- P3$rows[[j]]; sp <- sqrt(r3$tau2 + r3$se^2)
P3$rows[[j]]$pi_lo <- r3$theta - qt(0.975, r3$k - 1) * sp; P3$rows[[j]]$pi_hi <- r3$theta + qt(0.975, r3$k - 1) * sp
S4 <- msum("original", "501"); S4$n_false_reassurance <- S4$n_false_reassurance + 1
base_fail <- sum(!compare_capture(base, ref[["501"]], "k2")$pass)
plants <- list(
  P1 = sum(!compare_capture(P1, ref[["501"]], "k2")$pass) > base_fail,
  P2 = sum(!compare_capture(P2, ref[["501"]], "k2")$pass) > base_fail,
  P3 = sum(!compare_capture(P3, ref[["501"]], "k2")$pass) > base_fail,
  P4 = sum(!compare_summary(S4, ref[["501"]], "k2", "x", "C501")$pass) > sum(!compare_summary(msum("original", "501"), ref[["501"]], "k2", "x", "C501")$pass))
lab <- c(P1 = "pi_hi x (1+1e-8)", P2 = "one eligible review dropped", P3 = "PI with t_(k-1)", P4 = "summary n_false_reassurance + 1")
for (nm in names(plants)) { cat(sprintf("planted %s (%s, %s): %s\n", nm, lab[[nm]], base$rows[[j]]$file, if (plants[[nm]]) "REJECTED" else "NOT REJECTED"))
  if (!plants[[nm]]) status <- 1L }
cat(sprintf("PLANTED DEFECTS: %d/%d rejected\n", sum(unlist(plants)), length(plants)))

## 7 pre-registered analyses
kinds <- rbind(kinds_table(ref[["501"]], "C501"), kinds_table(ref[["595"]], "C595"))
heads <- rbind(headline_rows(ref[["501"]], "C501"), headline_rows(ref[["595"]], "C595"))
bnd <- rbind(bands[["501"]], bands[["595"]])
write.csv(kinds, "results/kinds.csv", row.names = FALSE); write.csv(heads, "results/headlines.csv", row.names = FALSE)
write.csv(bnd, "results/i2_bands.csv", row.names = FALSE)
write.csv(rbind(per_review(ref[["501"]], "C501"), per_review(ref[["595"]], "C595")), "results/per_review.csv", row.names = FALSE)
cat("\nKINDS OF ITEM\n"); print(kinds, row.names = FALSE)
cat("\nHEADLINES (false reassurance = CI excludes 0 and PI includes 0, among CI excludes 0)\n"); print(heads, row.names = FALSE)
cat("\nI2 BANDS (figure-3 rule)\n"); print(bnd, row.names = FALSE)

## 8 counts vs expected
tot <- function(ch) list(passed = sum(ch$pass), total = nrow(ch))
counts <- list(oracle_selfchecks = tot(self), G1_original = tot(orig$G1), G2_original = tot(orig$G2),
               G1_fixed = if (has_fixed) tot(fixed$G1) else NULL, G2_fixed = if (has_fixed) tot(fixed$G2) else NULL,
               G3_provenance = tot(g3), stated_numbers_matching = list(passed = sum(cl$match), total = nrow(cl)),
               engine_61c7cc3_identical = eng_same, planted = plants)
writeLines(toJSON(counts, auto_unbox = TRUE, pretty = TRUE), "results/gate_counts.json")
if (has_fixed && !all(fixed$G1$pass, fixed$G2$pass)) status <- 1L
if (file.exists("expected/paper_values.json")) {
  ex <- fromJSON("expected/paper_values.json", simplifyVector = FALSE)
  same_g <- identical(toJSON(ex$gate, auto_unbox = TRUE), toJSON(counts, auto_unbox = TRUE))
  hv <- setNames(heads$pct, paste(heads$corpus, heads$variant)); hn <- setNames(paste(heads$n_false_reassurance, heads$n_significant, sep = "/"), names(hv))
  same_h <- all(vapply(ex$headlines, function(h) isTRUE(abs(hv[[h$key]] - h$pct) < 1e-9) && identical(hn[[h$key]], h$fraction), TRUE))
  cat("expected/paper_values.json gate counts:", if (same_g) "MATCH" else "MISMATCH", "| headlines:", if (same_h) "MATCH" else "MISMATCH", "\n")
  if (!same_g || !same_h) status <- 1L
} else fail("expected/paper_values.json missing")
cat(if (status == 0) "GATE PASS\n" else "GATE FAIL\n")
quit(status = status)
