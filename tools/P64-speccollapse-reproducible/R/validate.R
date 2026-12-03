# One-command validation.   Rscript --no-environ R/validate.R [--recapture]
# 1 rebuilds the corpus and the R oracle in a temporary folder and requires byte-identical output and passing self-checks;
# 2 (--recapture) re-runs the Node and Python captures and requires byte-identical captures;
# 3 scores every capture (original and, if present, fixed) against the oracle (PREREG s1);
# 4 runs the planted defects PD1-PD4; 5 scores the simulations (PREREG s2); 6 checks expected/paper_values.json.
# Exit status 0 = GATE PASS. --score-only skips steps 1 and 2 (development; not a pass of the archive).
source("R/common.R"); source("R/compare.R")
args <- commandArgs(TRUE); recapture <- "--recapture" %in% args; rebuild <- !("--score-only" %in% args)
commit <- if (file.exists("COMMIT")) readLines("COMMIT", warn = FALSE)[1] else
  tryCatch(system2("git", c("rev-parse", "HEAD"), stdout = TRUE, stderr = FALSE), error = function(e) "unknown")
cat("validate.R  archive commit:", commit, "\n")
cat("R", as.character(getRversion()), "| metafor", as.character(packageVersion("metafor")), "| metadat",
    as.character(packageVersion("metadat")), "| jsonlite", as.character(packageVersion("jsonlite")), "\n")
problems <- character(); prob <- function(...) { m <- paste0(...); problems <<- c(problems, m); cat("  PROBLEM:", m, "\n") }
md5 <- function(f) unname(tools::md5sum(f))
RS <- file.path(R.home("bin"), "Rscript")

# 1 rebuild corpus and oracle
tmp <- tempfile("p64v_"); dir.create(tmp)
Sys.setenv(P64_OUT = tmp)
if (rebuild) for (sc in c("R/build_corpus.R", "R/oracle.R")) {
  rc <- system2(RS, c("--no-environ", sc), stdout = TRUE, stderr = TRUE); cat(paste0("  [", sc, "] ", tail(rc, 1)), sep = "\n")
}
Sys.unsetenv("P64_OUT")
if (rebuild) for (f in c("corpus/corpus.json", "corpus/mc_a.json", "corpus/mc_b.json", "refs/oracle.json", "results/oracle_selfchecks.csv")) {
  g <- file.path(tmp, f)
  if (!file.exists(g)) prob("rebuild did not produce ", f) else if (md5(g) != md5(f)) prob("rebuilt ", f, " differs from the archive")
}
sc <- read.csv("results/oracle_selfchecks.csv")
cat(sprintf("oracle self-checks: %d/%d\n", sum(sc$pass), nrow(sc)))
if (!all(sc$pass)) prob("oracle self-checks fail")

# 2 recapture
if (recapture) {
  keep <- file.path(tmp, "cap0"); dir.create(keep)
  vs <- intersect(c("original", "fixed"), list.dirs("app", full.names = FALSE, recursive = FALSE))
  for (v in vs) {
    old <- c(sprintf("captured/%s_%s.json", c("allmeta", "atlas", "python"), v))
    file.copy(old, keep, overwrite = TRUE)
    system2("node", c("harness/run_app.cjs", v), stdout = TRUE, stderr = TRUE)
    system2(Sys.getenv("P64_PYTHON", "python"), c("-P", "harness/run_python.py", v), stdout = TRUE, stderr = TRUE)
    for (f in old) if (md5(f) != md5(file.path(keep, basename(f)))) prob("recapture differs: ", f) else cat("  recapture identical:", f, "\n")
  }
}

# 3 score
ref <- read_json_list("refs/oracle.json")
variants <- Filter(function(v) all(file.exists(sprintf("captured/%s_%s.json", names(ENGINES), v))), c("original", "fixed"))
if (!length(variants)) stop("no captures")
final <- tail(variants, 1)
gate <- list(); scored <- list()
for (v in variants) {
  dfs <- lapply(names(ENGINES), function(e) score_engine(e, read_json_list(sprintf("captured/%s_%s.json", e, v))$items, ref))
  df <- do.call(rbind, dfs); scored[[v]] <- df
  df$scope <- ifelse(grepl("^MCB", df$item), "MC-sub", "corpus")
  write.csv(df[!df$pass, ], sprintf("results/failures-%s.csv", v), row.names = FALSE)
  key <- paste(df$engine, df$scope, df$quantity, sep = "|"); u <- unique(key)
  agg <- data.frame(group = u, n = as.integer(table(key)[u]), pass = as.integer(tapply(df$pass, key, sum)[u]),
                    max_normdiff = as.numeric(tapply(df$normdiff, key, max)[u]))
  write.csv(agg, sprintf("results/summary-%s.csv", v), row.names = FALSE)
  for (e in names(ENGINES)) {
    d <- df[df$engine == e, ]
    gate[[v]][[e]] <- list(pass = sum(d$pass), n = nrow(d),
      corpus = c(pass = sum(d$pass[d$scope == "corpus"]), n = sum(d$scope == "corpus")),
      mc_sub = c(pass = sum(d$pass[d$scope == "MC-sub"]), n = sum(d$scope == "MC-sub")))
    cat(sprintf("GATE %-8s %-7s %6d/%-6d (corpus %d/%d, MC-sub %d/%d)\n", v, e, sum(d$pass), nrow(d),
                sum(d$pass[d$scope == "corpus"]), sum(d$scope == "corpus"), sum(d$pass[d$scope == "MC-sub"]), sum(d$scope == "MC-sub")))
    am <- if (e == "allmeta") d else d[d$item != "MCB2_r09", ]   # PREREG A4 (post hoc)
    gate[[v]][[e]]$amended_A4 <- c(pass = sum(am$pass), n = nrow(am))
    cat(sprintf("     amended A4 (post hoc) %d/%d
", sum(am$pass), nrow(am)))
    if (v == final && sum(am$pass) != nrow(am)) prob(sprintf("gate %s %s amended %d/%d", v, e, sum(am$pass), nrow(am)))
  }
}

# 4 planted defects (on the final variant)
nfail <- function(e, items) sum(!score_engine(e, items, ref)$pass)
base <- lapply(setNames(names(ENGINES), names(ENGINES)), function(e) read_json_list(sprintf("captured/%s_%s.json", e, final))$items)
b0 <- sapply(names(ENGINES), function(e) sum(!scored[[final]]$pass[scored[[final]]$engine == e]))
pd <- list()
x <- base$allmeta; x[["B1_bcg"]]$wl$hi <- x[["B1_bcg"]]$wl$hi * (1 + 1e-8); pd$PD1 <- nfail("allmeta", x) - b0[["allmeta"]]
x <- base$allmeta; stopifnot("C5_k6" %in% names(x)); x[["C5_k6"]] <- NULL; pd$PD2 <- nfail("allmeta", x) - b0[["allmeta"]]
x <- base$atlas; x[["B1_bcg"]]$specs[[length(x[["B1_bcg"]]$specs)]] <- NULL; x[["B1_bcg"]]$n <- x[["B1_bcg"]]$n - 1
pd$PD3 <- nfail("atlas", x) - b0[["atlas"]]

# 5 simulations
vA <- c(0.0154, 0.0200, 0.0312, 0.0356, 0.0368, 0.0393, 0.0512, 0.0628, 0.0636, 0.1946)
A <- read_json_list("corpus/mc_a.json"); subs <- lapply(A$subsets, function(s) unlist(s) + 1L)
w <- 1 / vA; Ws <- sapply(subs, function(s) sum(w[s])); ni <- sapply(1:10, function(i) sum(sapply(subs, function(s) i %in% s)))
a <- w * ni / sum(Ws); Vtrue <- sum(a^2 * vA); Vclaim <- 1 / sum(Ws); z <- qnorm(0.975)
exact <- list(A1_naive = 2 * pnorm(z / 6) - 1, A1_wl = 2 * pnorm(qt(0.975, 9)) - 1, A2_naive = 2 * pnorm(z * sqrt(Vclaim / Vtrue)) - 1)
mc <- list(); mcchecks <- list()
for (v in variants) for (e in names(ENGINES)) {
  f <- sprintf("results/mc_%s_%s.json", e, v); if (!file.exists(f)) { if (v == final) prob("missing ", f); next }
  m <- read_json_list(f); R <- m$mc_a$A1$R
  p <- c(A1_naive = m$mc_a$A1$naive_covered, A1_wl = m$mc_a$A1$wl_covered, A2_naive = m$mc_a$A2$naive_covered,
         A2_wl = m$mc_a$A2$wl_covered) / R
  for (q in names(exact)) {
    se <- sqrt(exact[[q]] * (1 - exact[[q]]) / R); ok <- abs(p[[q]] - exact[[q]]) <= 3 * se
    mcchecks[[length(mcchecks) + 1]] <- data.frame(variant = v, engine = e, check = q, mc = p[[q]], exact = exact[[q]], mcse = se, pass = ok)
  }
  ok <- p[["A2_wl"]] >= 0.95 - 3 * sqrt(0.95 * 0.05 / R)
  mcchecks[[length(mcchecks) + 1]] <- data.frame(variant = v, engine = e, check = "A2_wl>=0.95-3SE", mc = p[["A2_wl"]], exact = NA,
                                                 mcse = sqrt(p[["A2_wl"]] * (1 - p[["A2_wl"]]) / R), pass = ok)
  if (e == "allmeta" && v == final) pd$PD4 <- as.integer(abs(p[["A1_naive"]] - exact$A1_wl) > 3 * sqrt(exact$A1_wl * (1 - exact$A1_wl) / R))
  b <- do.call(rbind, lapply(m$mc_b, as.data.frame))
  b$cov_naive <- b$naive_covered / b$R; b$cov_wl <- b$wl_covered / b$R; b$cov_single <- b$single_covered / b$R
  b$mcse_naive <- sqrt(b$cov_naive * (1 - b$cov_naive) / b$R); b$mcse_wl <- sqrt(b$cov_wl * (1 - b$cov_wl) / b$R)
  b$mcse_single <- sqrt(b$cov_single * (1 - b$cov_single) / b$R); b$concord_robust_rate <- b$concord_robust / b$R
  SE0 <- sqrt(0.95 * 0.05 / 2000)
  b$H1 <- b$cov_naive <= 0.95 - 3 * SE0; b$H2 <- b$cov_wl >= 0.95 - 3 * SE0; b$H3 <- abs(b$cov_wl - 0.95) <= 3 * SE0
  b$variant <- v; b$engine <- e; mc[[paste(v, e)]] <- b
}
mcc <- do.call(rbind, mcchecks); write.csv(mcc, "results/mc_a_checks.csv", row.names = FALSE)
mcb <- do.call(rbind, mc); write.csv(mcb, "results/mc_b_table.csv", row.names = FALSE)
for (r in seq_len(nrow(mcc))) cat(sprintf("MC-A %-8s %-7s %-16s mc=%.4f exact=%s mcse=%.4f %s\n", mcc$variant[r], mcc$engine[r],
  mcc$check[r], mcc$mc[r], ifelse(is.na(mcc$exact[r]), "  -   ", sprintf("%.4f", mcc$exact[r])), mcc$mcse[r], ifelse(mcc$pass[r], "PASS", "FAIL")))
if (any(!mcc$pass[mcc$variant == final])) prob("MC-A known-answer checks fail on ", final)
for (k in names(mc)) { b <- mc[[k]]
  cat(sprintf("MC-B %-17s H1 %d/9  H2 %d/9  H3 %d/9  WL coverage %.3f-%.3f  naive %.3f-%.3f  single %.3f-%.3f\n", k, sum(b$H1), sum(b$H2),
              sum(b$H3), min(b$cov_wl), max(b$cov_wl), min(b$cov_naive), max(b$cov_naive), min(b$cov_single), max(b$cov_single))) }
for (q in names(pd)) { cat(sprintf("planted %s: %d new failing checks -> %s\n", q, pd[[q]], ifelse(pd[[q]] > 0, "REJECTED (good)", "NOT DETECTED")))
  if (pd[[q]] <= 0) prob("planted defect ", q, " not detected") }

# 6 paper values
pv <- list(commit_note = "values recomputed by R/validate.R from the files named in each entry", final_variant = final)
for (v in variants) pv$gate[[v]] <- gate[[v]]
pv$oracle_selfchecks <- c(pass = sum(sc$pass), n = nrow(sc))
pv$planted <- pd
pv$mc_a <- lapply(split(mcc, seq_len(nrow(mcc))), function(r) list(variant = r$variant, engine = r$engine, check = r$check,
  mc = round(r$mc, 6), exact = if (is.na(r$exact)) NULL else round(r$exact, 6), mcse = round(r$mcse, 6), pass = r$pass))
names(pv$mc_a) <- NULL
pv$mc_b <- lapply(split(mcb, seq_len(nrow(mcb))), function(r) list(variant = r$variant, engine = r$engine, k = r$k, tau2 = r$tau2,
  cov_naive = r$cov_naive, cov_wl = r$cov_wl, cov_single = r$cov_single, concord_robust_rate = r$concord_robust_rate,
  mean_width_naive = round(r$mean_width_naive, 6), mean_width_wl = round(r$mean_width_wl, 6), mean_width_single = round(r$mean_width_single, 6),
  H1 = r$H1, H2 = r$H2, H3 = r$H3))
names(pv$mc_b) <- NULL
wex <- list()
for (v in variants) for (e in names(ENGINES)) { it <- read_json_list(sprintf("captured/%s_%s.json", e, v))$items[["W1_axfors2021_hcq"]]
  wex[[paste(v, e)]] <- list(variant = v, engine = e, n_specs = it$n, naive = it$naive, wl = it$wl, pct = it$pct) }
names(wex) <- NULL
pv$worked_example <- list(app = wex, oracle = lapply(ref[["W1_axfors2021_hcq"]][c("atlas", "allmeta")], function(g) g[c("n", "pct", "naive", "wl")]),
  k = length(read_json_list("corpus/corpus.json")[[7]]$yi))
write_json_exact(pv, "results/paper_values_computed.json")
if (!file.exists("expected/paper_values.json")) prob("expected/paper_values.json missing (copy results/paper_values_computed.json after review)") else
  if (md5("expected/paper_values.json") != md5("results/paper_values_computed.json")) prob("paper values differ from expected/paper_values.json")

cat(if (length(problems)) sprintf("GATE FAIL (%d problems)\n", length(problems)) else "GATE PASS\n")
quit(status = if (length(problems)) 1 else 0)
