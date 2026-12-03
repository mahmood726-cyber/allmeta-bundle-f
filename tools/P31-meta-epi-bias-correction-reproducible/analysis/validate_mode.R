# validate_mode(): one validation pass (original or fixed pipeline), optionally with a planted defect.
# Returns list(gate, npass, n, counts, B). Blocks and tolerances: see PREREG.md (incl. amendments 1 and 2).
validate_mode <- function(mode, snap, run, plant = "none", outd, pin, ledger_csv) {
  fixed <- mode == "fixed"
  corpus <- file.path(snap, "data/processed/EXPANDED_DATASET_300_COMPARISONS.rds")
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
  AC <- rbind(A, checks_C(orc, pv), checks_C2(orc, tight_values(rows)))
  stat_ok <- TRUE
  if (fixed) {
    pw <- power_fixed(rows$ror_se)
    CP <- do.call(rbind, lapply(seq_along(pw), function(i) {
      x <- cmp_leaf(names(pw)[i], pw[[i]], got$e$power_analysis$Power[i], 0); x$block <- "C-power"; x }))
    sm <- got$s$selection_models; sm <- sm[grepl("^stepfun", names(sm))]
    C3 <- do.call(rbind, lapply(names(sm), function(nm) {
      m <- sm[[nm]]; o <- selmodel_step(y, v, m$steps)
      g3 <- c(est = m$estimate, tau2 = m$tau2, setNames(m$delta[-1], paste0("delta", 1 + seq_along(m$delta[-1]))))
      do.call(rbind, lapply(names(g3), function(q) {
        x <- cmp_leaf(paste0(nm, ":", q), o[[q]], g3[[q]], 1e-4); x$block <- "C3"; x }))
    }))
    qp <- quad_posterior(y, v)
    stat_ok <- abs(got$b$posterior_mean - qp[["quad_mu"]]) < 0.01 && abs(got$b$tau_mean - qp[["quad_tau"]]) < 0.02
    cat(sprintf("  statistical check (not counted): Gibbs mu %.4f vs quadrature %.4f; tau %.4f vs %.4f -> %s\n",
                got$b$posterior_mean, qp[["quad_mu"]], got$b$tau_mean, qp[["quad_tau"]], if (stat_ok) "OK" else "FAIL"))
    AC <- rbind(AC, CP, C3)
  }
  if (plant == "P2") AC <- AC[!grepl("^hk_", AC$path), ]                     # planted: drop the Hartung-Knapp configuration

  pin <- pin[pin$mode == mode, ]
  count_ok <- TRUE; counts <- list()
  for (bk in unique(c(pin$block, AC$block))) {
    n <- sum(AC$block == bk); p <- sum(AC$pass[AC$block == bk]); want <- pin$n[pin$block == bk]
    if (length(want) != 1 || want != n) count_ok <- FALSE
    counts[[bk]] <- c(passed = p, n = n)
    cat(sprintf("  block %-8s %6d/%-6d passed (pinned %s)\n", bk, p, n, if (length(want)) want else "none"))
  }
  ledger <- read.csv(ledger_csv, stringsAsFactors = FALSE)
  B <- checks_B(ledger, derive_keys(got, rows), nrow(readRDS(corpus)))
  dir.create(outd, showWarnings = FALSE, recursive = TRUE)
  write.csv(AC, file.path(outd, "checks.csv"), row.names = FALSE)
  write.csv(B, file.path(outd, "ledger_B.csv"), row.names = FALSE)
  npass <- sum(AC$pass)
  list(gate = npass == nrow(AC) && count_ok && stat_ok, npass = npass, n = nrow(AC), count_ok = count_ok, counts = counts,
       B = B, failures = AC[!AC$pass, c("path", "ref", "got", "diff", "tol")])
}
