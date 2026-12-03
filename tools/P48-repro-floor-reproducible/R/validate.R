# One command:  Rscript --no-environ R/validate.R      (run from the archive root)
# Environment: P48_PYTHON  python with numpy 2.5.4 scipy 1.18.1 pandas 3.1.0 pyreadr 0.5.9 (default ../venv/Scripts/python.exe)
#              P48_PW70_CLONE  optional existing Pairwise70 clone (else corpus/fetch_corpus.py clones from GitHub)
#              P48_UNIT  A (default; the pre-registered unit, one MA = review file x Analysis.number) or B (PREREG A4,
#                        post hoc: one MA = review file x Analysis.group x Analysis.number, the Cochrane comparison x
#                        analysis). Unit A writes work/, results/ and checks captured/SHA256SUMS and
#                        expected/paper_values.json; unit B writes work/unitB/, results_unitB/ and checks
#                        captured/SHA256SUMS_unitB and expected/paper_values_unitB.json. G2 (the repository's claims on
#                        its own unit) runs on unit A only. Unit B also runs the A4 analyses (analysis/), which read the
#                        unit-A work/ outputs, so run unit A first.
# Exit 0 = GATE PASS. Every version check fails closed.
t0 <- Sys.time()
here <- dirname(normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])))
root <- normalizePath(file.path(here, ".."), winslash = "/")
setwd(root)
die <- function(...) { cat("GATE FAIL:", ..., "\n"); quit(status = 1) }
need <- c(metafor = "5.2.1", jsonlite = "2.0.0")
if (as.character(getRversion()) != "4.6.0") die("R", as.character(getRversion()), "!= 4.6.0")
for (p in names(need)) { v <- tryCatch(as.character(packageVersion(p)), error = function(e) "missing")
  if (v != need[[p]]) die(p, v, "!=", need[[p]]) }
source(file.path(here, "common.R")); source(file.path(here, "compare.R"))
py <- Sys.getenv("P48_PYTHON", normalizePath(file.path(root, "..", "venv", "Scripts", "python.exe"), mustWork = FALSE))
if (!file.exists(py)) die("python not found:", py)
pyv <- system2(py, c("-I", "-c", shQuote("import sys,numpy,scipy,pandas,pyreadr;print(sys.version.split()[0],numpy.__version__,scipy.__version__,pandas.__version__,pyreadr.__version__)")), stdout = TRUE)
if (!identical(pyv, "3.13.13 2.5.4 1.18.1 3.1.0 0.5.9")) die("python stack:", pyv)
cat("versions OK: R 4.6.0 metafor 5.2.1 jsonlite 2.0.0; python", pyv, "\n")
UNIT <- Sys.getenv("P48_UNIT", "A"); if (!UNIT %in% c("A", "B")) die("P48_UNIT must be A or B, got", UNIT)
Sys.setenv(P48_UNIT = UNIT)  # read by app/*/metaaudit/loader.py and R/oracle.R (PREREG A4)
WD <- if (UNIT == "B") "work/unitB" else "work"; RD <- if (UNIT == "B") "results_unitB" else "results"
cat("unit", UNIT, "->", WD, RD, "\n")
if (UNIT == "B" && !all(file.exists(file.path("work", c("oracle.csv", "atlas-original.csv", "atlas-fixed.csv", "atlas-fixed_eps.csv")))))
  die("P48_UNIT=B needs the unit-A run first (work/oracle.csv and work/atlas-*.csv; run without P48_UNIT)")

# 1. corpus
fa <- c("-I", "corpus/fetch_corpus.py"); cl <- Sys.getenv("P48_PW70_CLONE"); if (nzchar(cl)) fa <- c(fa, "--clone", cl)
if (system2(py, fa) != 0) die("corpus verification")
data_dir <- file.path(root, "corpus", "data595")

# 2. app runs (the app's own engine)
for (dd in c("work", WD, RD, "captured")) dir.create(dd, showWarnings = FALSE)
labels <- c("original", if (dir.exists("app/fixed")) "fixed", if (dir.exists("app/fixed_eps")) "fixed_eps")  # A2
sha <- function(f) { r <- system2(py, c("-I", "-c", shQuote(sprintf("import hashlib;print(hashlib.sha256(open(r'%s','rb').read()).hexdigest())", f))), stdout = TRUE); r }
caps <- c()
for (lb in labels) {
  if (system2(py, c("harness/run_app.py", file.path("app", lb), file.path("app", lb, "metaaudit"), data_dir, WD, lb)) != 0)
    die("app run", lb)
  caps[paste0("atlas-", lb, ".csv")] <- sha(file.path(WD, paste0("atlas-", lb, ".csv")))
  caps[paste0("dashboard-", lb, ".html")] <- sha(file.path(WD, paste0("dashboard-", lb, ".html")))
}

# 3. oracle
if (system2(file.path(R.home("bin"), "Rscript"), c("--no-environ", "R/oracle.R", data_dir, file.path(WD, "oracle.csv"),
                                                     file.path(RD, "oracle-selfchecks.csv"))) != 0) die("oracle")
caps["oracle.csv"] <- sha(file.path(WD, "oracle.csv"))
capf <- if (UNIT == "B") "captured/SHA256SUMS_unitB" else "captured/SHA256SUMS"
if (file.exists(capf)) {
  want <- read.table(capf, col.names = c("h", "f"), stringsAsFactors = FALSE)
  bad <- want$f[want$h != caps[want$f] | is.na(caps[want$f])]
  if (length(bad)) die("capture hashes differ from captured/SHA256SUMS:", paste(bad, collapse = ", "))
  cat("captures identical to captured/SHA256SUMS (", nrow(want), "files )\n")
} else writeLines(paste(caps, names(caps), sep = "  "), capf)
scd <- read.csv(file.path(RD, "oracle-selfchecks.csv"))
orc <- read_oracle(file.path(WD, "oracle.csv"))

# 4. G1
gc <- list()
for (lb in labels) {
  app <- read_app(file.path(WD, paste0("atlas-", lb, ".csv")))
  r <- g1(app, orc)
  write.csv(r$summary, file.path(RD, sprintf("summary-G1-%s.csv", lb)), row.names = FALSE)
  write.csv(r$failures, file.path(RD, sprintf("failures-G1-%s.csv", lb)), row.names = FALSE)
  tt <- r$summary[r$summary$quantity == "TOTAL", ]
  gc[[paste0("G1_", lb)]] <- sprintf("%d/%d", tt$passed, tt$n)
  cat(sprintf("G1 %s: %d/%d\n", lb, tt$passed, tt$n))
  r3 <- g1(app, orc, boundary = TRUE)
  write.csv(r3$summary, file.path(RD, sprintf("summary-G1-%s-A3.csv", lb)), row.names = FALSE)
  t3 <- r3$summary[r3$summary$quantity == "TOTAL", ]
  gc[[paste0("G1_", lb, "_A3")]] <- sprintf("%d/%d", t3$passed, t3$n)
  cat(sprintf("G1 %s (A3 boundary rule, post hoc): %d/%d
", lb, t3$passed, t3$n))
  assign(paste0("app_", lb), app)
}

# 5. G2 provenance of the repo's claims (app original re-run; unit A only, PREREG A4)
h <- headline(app_original)
g2 <- NULL
if (UNIT == "A") {
claims <- list(MAs = 7545, reviews = 595, rows = 60360, focus_rows = 7545, fixed_failures = 1079, adaptive_failures = 1079,
               fixed_pct = 14.3, adaptive_pct = 14.3, fixed_pct_binary = 12.9, fixed_pct_continuous = 25.0, fixed_pct_giv = 27.0)
g2 <- data.frame(claim = names(claims), claimed = unlist(claims), rerun = sapply(names(claims), function(n) h[[n]]),
                 source = c("README/E156 body", "README/E156 body", "commit 9decfd2/dashboard JSON", "dashboard JSON",
                            "dashboard JSON", "dashboard JSON", "README/dashboard/E156 S4", "README/dashboard",
                            "baseline.json/E156 S4", "baseline.json/E156 S4 (25-27%)", "baseline.json/E156 S4 (25-27%)"))
g2$match <- abs(g2$claimed - g2$rerun) < 1e-9
fx <- fromJSON("app/original/tests/fixtures/smoke_10_mas.json")$rows
m <- match(paste(fx$ma_id, fx$scenario, fx$rounding_mode), paste(app_original$ma_id, app_original$scenario, app_original$rounding_mode))
fxok <- !is.na(m)
if (any(fxok)) { A <- app_original[m[fxok], ]; F <- fx[fxok, ]
  fxok[fxok] <- A$data_type == F$data_type & abs(round(A$truth_pooled, 12) - F$truth_pooled) < 1e-10 &
    abs(round(A$rounded_pooled, 12) - F$rounded_pooled) < 1e-10 & abs(round(A$delta, 12) - F$delta) < 1e-10 &
    (A$exceeds_fixed == (F$exceeds_fixed == "True")) & (A$exceeds_adaptive == (F$exceeds_adaptive == "True")) }
tb <- function(f) { x <- readLines(f, warn = FALSE); i <- grep("<tbody>", x); j <- grep("</tbody>", x); x[(i + 1):(j - 1)] }
dsh_c <- tb("app/original/docs/index.html"); dsh_r <- tb(file.path(WD, "dashboard-original.html"))
dshok <- length(dsh_c) == length(dsh_r) && all(dsh_c == dsh_r)
g2 <- rbind(g2, data.frame(claim = c("smoke fixture rows (80)", "dashboard drill-down rows (50)"), claimed = c(80, length(dsh_c)),
                           rerun = c(sum(fxok), if (length(dsh_c) == length(dsh_r)) sum(dsh_c == dsh_r) else 0),
                           source = c("tests/fixtures/smoke_10_mas.json", "docs/index.html"),
                           match = c(all(fxok) && length(fxok) == 80, dshok)))
write.csv(g2, file.path(RD, "G2-provenance.csv"), row.names = FALSE)
gc$G2 <- sprintf("%d/%d", sum(g2$match), nrow(g2)); cat("G2 claims reproduced:", gc$G2, "\n")
}

# 6. G3 / D2
ho <- headline(orc)
hl <- data.frame(quantity = names(h), app_original = unlist(h), oracle = unlist(ho[names(h)]))
for (lb in setdiff(labels, "original")) hl[[paste0("app_", lb)]] <- unlist(headline(get(paste0("app_", lb)))[names(h)])
f <- orc[orc$scenario == "forest_plot_extraction" & orc$rounding_mode == "adaptive", ]
ci <- wilson(sum(f$exceeds_fixed), nrow(f)); ex <- hl[1:2, ]; ex[] <- NA
ex$quantity <- c("oracle_fixed_pct_wilson_lo", "oracle_fixed_pct_wilson_hi"); ex$oracle <- round(100 * ci, 2); hl <- rbind(hl, ex)
write.csv(hl, file.path(RD, "headlines.csv"), row.names = FALSE)
dd <- d2(orc); write.csv(dd, file.path(RD, "d2_display_agreement.csv"), row.names = FALSE)
fa <- app_original[match(key(f), key(app_original)), ]
xt <- data.frame(item = c("focus app fail & oracle not", "focus oracle fail & app not", "focus app NaN & oracle defined",
                          "focus both defined & truth differs"),
                 n = c(sum(fa$exceeds_fixed & !f$exceeds_fixed), sum(!fa$exceeds_fixed & f$exceeds_fixed),
                       sum(is.na(fa$truth_pooled) & !is.na(f$truth_pooled)),
                       sum(!is.na(fa$truth_pooled) & !is.na(f$truth_pooled) & abs(fa$truth_pooled - f$truth_pooled) > 1e-9 * pmax(1, abs(f$truth_pooled)))))
write.csv(xt, file.path(RD, "focus_crosstab_original_vs_oracle.csv"), row.names = FALSE)

# 7. planted defects (against the last label's capture; each must make G1 fail)
final <- if ("fixed" %in% labels) "fixed" else "original"  # A2
base <- get(paste0("app_", final))
pl <- list()
i1 <- which(base$scenario == "forest_plot_extraction" & base$rounding_mode == "adaptive" & !is.na(base$rounded_pooled))[1]
p <- base; p$rounded_pooled[i1] <- p$rounded_pooled[i1] + 0.005; p$delta[i1] <- p$delta[i1] + 0.005; pl$P1 <- p
r1 <- sort(unique(base$review_id))[1]; pl$P2 <- base[base$review_id != r1, ]
i3 <- which(!is.na(base$truth_pooled))[1]; p <- base; p$truth_pooled[i3] <- p$truth_pooled[i3] + 1e-8 * max(1, abs(p$truth_pooled[i3])); pl$P3 <- p
p <- base; p$exceeds_fixed[1] <- !p$exceeds_fixed[1]; pl$P4 <- p
pr <- data.frame(defect = names(pl), description = c("rounded_pooled + 0.005 on one focus row", paste("drop review", r1),
                                                     "truth_pooled + 1e-8 x max(1,|x|) on one row", "flip exceeds_fixed on one row"),
                 g1 = sapply(pl, function(p) { s <- g1(p, orc)$summary; t <- s[s$quantity == "TOTAL", ]; sprintf("%d/%d", t$passed, t$n) }),
                 rejected = sapply(pl, function(p) !g1(p, orc)$pass))
write.csv(pr, file.path(RD, "planted.csv"), row.names = FALSE)
gc$planted <- sprintf("%d/%d rejected", sum(pr$rejected), nrow(pr))
gc$selfchecks <- sprintf("%d/%d", sum(scd$n - scd$failed), sum(scd$n))
gc$oracle_meta <- fromJSON(file.path(RD, "oracle-selfchecks-meta.json"))
writeLines(toJSON(gc, auto_unbox = TRUE, pretty = TRUE), file.path(RD, "gate_counts.json"))

# 7b. A4 analyses behind numbers reported for unit B (PREREG A4); each writes a small results file, no per-study value
a4 <- list(); a4_ok <- TRUE
if (UNIT == "B") {
  rs <- file.path(R.home("bin"), "Rscript")
  st <- c(ngrp = system2(rs, c("--no-environ", "analysis/ngrp.R", data_dir, "work/unitB/ngrp.csv", file.path(RD, "a4_ngrp.csv"))),
          control = system2(py, c("-I", "analysis/p48_control.py", "work", WD, "work/unitB/ngrp.csv", file.path(RD, "a4_control.csv"))),
          und = system2(rs, c("--no-environ", "analysis/p48_und10.R", data_dir, file.path(WD, "atlas-original.csv"),
                              file.path(RD, "a4_undefined_original.csv"))),
          j371 = system2(py, c("-I", "analysis/p48_371.py", "work/atlas-original.csv", "work/unitB/ngrp.csv", file.path(RD, "a4_371.csv"))))
  if (any(st != 0)) { cat("A4 analysis failed:", names(st)[st != 0], "\n"); a4_ok <- FALSE }
  for (nm in c("a4_ngrp", "a4_control", "a4_undefined_original", "a4_371"))
    a4[[nm]] <- tryCatch(read.csv(file.path(RD, paste0(nm, ".csv")), stringsAsFactors = FALSE), error = function(e) NULL)
}

# 8. paper values
pv_ok <- TRUE
pvf <- if (UNIT == "B") "expected/paper_values_unitB.json" else "expected/paper_values.json"
if (UNIT == "B" && !file.exists(pvf)) die(pvf, "missing")
if (file.exists(pvf)) {
  pv <- fromJSON(pvf, simplifyVector = FALSE)
  cur <- c(list(gate_counts = gc, headlines = hl, d2 = dd, g2 = g2, xt = xt), a4)
  for (it in pv$values) {
    got <- tryCatch(eval(parse(text = it$expr), envir = cur), error = function(e) NA)
    okv <- if (is.numeric(it$value)) isTRUE(abs(as.numeric(got) - it$value) < 1e-9) else identical(as.character(got), it$value)
    if (!okv) { cat("paper value mismatch:", it$id, "expected", format(it$value), "got", format(got), "\n"); pv_ok <- FALSE }
  }
  cat("paper values:", length(pv$values), "checked,", if (pv_ok) "all equal" else "MISMATCH", "\n")
}

ok <- all(scd$failed == 0) && all(pr$rejected) && pv_ok && a4_ok &&
  { s <- read.csv(file.path(RD, sprintf("summary-G1-%s-A3.csv", final))); t <- s[s$quantity == "TOTAL", ]; t$passed == t$n }  # A3
cat(sprintf("unit %s: self-checks %s; planted %s; G1 %s; elapsed %.1f min\n", UNIT, gc$selfchecks, gc$planted,
            paste(names(gc)[grepl("^G1", names(gc))], unlist(gc[grepl("^G1", names(gc))]), collapse = "; "),
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
if (ok) { cat("GATE PASS\n"); quit(status = 0) } else die("see results/ (final label:", final, ")")
