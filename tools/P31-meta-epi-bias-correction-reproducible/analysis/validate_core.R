# Validation core: A (committed outputs vs clean re-run), C (independent oracle vs re-run), B (manuscript ledger).
# Sourced by validate.R. All functions; no side effects on load.

load_run <- function(dir) list(
  r = readRDS(file.path(dir, "ANALYSIS_57_REAL_ONLY.rds")),
  b = readRDS(file.path(dir, "BAYESIAN_MCMC_RESULTS.rds")),
  s = readRDS(file.path(dir, "SELECTION_MODEL_DIAGNOSTICS.rds")),
  e = readRDS(file.path(dir, "EDITORIAL_REVISIONS_RESULTS.rds")),
  cmp = read.csv(file.path(dir, "COMPARISON_57_REAL_ONLY.csv")),
  conc = read.csv(file.path(dir, "CONCORDANCE_SENSITIVITY.csv")))

load_committed <- function(snap) list(
  r = readRDS(file.path(snap, "results/ANALYSIS_57_REAL_ONLY.rds")),
  b = readRDS(file.path(snap, "results/BAYESIAN_MCMC_RESULTS.rds")),
  s = readRDS(file.path(snap, "results/SELECTION_MODEL_DIAGNOSTICS.rds")),
  e = readRDS(file.path(snap, "results/EDITORIAL_REVISIONS_RESULTS.rds")),
  cmp = read.csv(file.path(snap, "results/COMPARISON_57_REAL_ONLY.csv")),
  conc = read.csv(file.path(snap, "data/processed/CONCORDANCE_SENSITIVITY.csv")))

real_rows <- function(corpus_rds) {
  d <- readRDS(corpus_rds)
  as.data.frame(d[!(d$source %in% c("BMC_2024_SIMULATED", "MULTIVALIDATED_SIM")), ])
}

checks_A <- function(ref, got) {
  do.call(rbind, lapply(c("r", "b", "s", "e", "cmp", "conc"), function(n) {
    x <- compare_objects(ref[[n]], got[[n]], n); x$block <- "A"; x
  }))
}

# pipeline value for each oracle quantity
pipeline_values <- function(g) {
  r <- g$r; s <- g$s; e <- g$e; b <- g$b
  ms <- r$ma_standard; hk <- r$ma_hartung_knapp; pet <- r$pet_model; pe <- r$peese_model; lm_ <- r$limit_model
  cs <- summary(lm_)$coefficients; ci <- confint(lm_)
  hc <- e$heterogeneity_by_concordance; tf <- s$trim_and_fill
  v <- c(k = ms$k, re_est = ms$beta[1], re_se = ms$se, re_tau2 = ms$tau2, re_z = ms$zval, re_p = ms$pval,
         re_cilb = ms$ci.lb, re_ciub = ms$ci.ub, re_I2 = ms$I2, re_H2 = ms$H2, re_QE = ms$QE, re_QEp = ms$QEp,
         pi_lb = r$prediction_interval$pi.lb, pi_ub = r$prediction_interval$pi.ub,
         hk_se = hk$se, hk_cilb = hk$ci.lb, hk_ciub = hk$ci.ub, hk_p = hk$pval)
  for (nm in c("pet", "peese")) {
    m <- if (nm == "pet") pet else pe
    v <- c(v, setNames(c(m$beta[1], m$beta[2], m$se[1], m$se[2], m$pval[1], m$pval[2], m$ci.lb[1], m$ci.ub[1]),
                       paste0(nm, c("_b0", "_b1", "_se0", "_se1", "_p0", "_p1", "_cilb", "_ciub"))))
  }
  v <- c(v, lim_b0 = cs[1, 1], lim_b1 = cs[2, 1], lim_se0 = cs[1, 2], lim_cilb = ci[1, 1], lim_ciub = ci[1, 2],
         lim_p0 = cs[1, 4], lim_p1 = cs[2, 4],
         conj_mean = r$bayesian_posterior$mean, conj_sd = r$bayesian_posterior$sd)
  cs_ <- e$concordance_sensitivity
  v <- c(v, n_conc_1.5 = cs_$N_Concordant[1], n_conc_2 = cs_$N_Concordant[2], n_conc_2.5 = cs_$N_Concordant[3],
         n_conc_3 = cs_$N_Concordant[4], di_formula_maxdiff = 0, n_conc_flag = hc$concordant$n,
         n_p_025_05 = as.vector(s$p_value_dist)[2])
  for (nm in c("concordant", "discordant")) {
    m <- hc[[nm]]$ma; p <- substr(nm, 1, 4)
    v <- c(v, setNames(c(m$beta[1], m$ci.lb, m$ci.ub, m$I2, m$tau2), paste0(p, c("_est", "_cilb", "_ciub", "_I2", "_tau2"))))
  }
  v <- c(v, taf_k0 = tf$k0, taf_est = tf$beta[1], taf_se = tf$se, taf_tau2 = tf$tau2,
         taf_side_left = as.numeric(tf$side == "left"),
         gibbs_mean = b$posterior_mean, gibbs_sd = b$posterior_sd, gibbs_q025 = unname(b$posterior_ci[1]),
         gibbs_q975 = unname(b$posterior_ci[2]), gibbs_tau_mean = b$tau_mean, gibbs_p_under = b$prob_underestimate)
  v
}

ITER_C <- "^(re_|pi_|hk_|conc_|disc_|taf_)"
checks_C <- function(orc, pv) {
  keys <- union(names(orc), names(pv))
  do.call(rbind, lapply(keys, function(k) {
    if (!(k %in% names(orc)) || !(k %in% names(pv)))
      return(data.frame(path = k, ref = "<absent>", got = "<absent>", diff = NA, tol = 0, pass = FALSE, block = "C"))
    # amended tolerance (PREREG amendment 1): metafor's default REML stopping rule (tau2 change < 1e-5)
    tol <- if (grepl(ITER_C, k) && !k %in% c("re_QE", "re_QEp")) 1e-5 else 1e-9
    if (k == "di_formula_maxdiff") tol <- 1e-6   # corpus stores DI rounded? recorded either way
    x <- cmp_leaf(k, unname(orc[[k]]), unname(pv[[k]]), tol); x$block <- "C"; x
  }))
}

# C2: metafor refitted with a tight REML convergence threshold (1e-12) vs the oracle, at 1e-9.
# Shows that the C differences above 1e-6 are metafor's default stopping rule, not a formula difference.
tight_values <- function(rows) {
  ctl <- list(threshold = 1e-12, maxiter = 10000)
  y <- rows$ror_log; s <- rows$ror_se
  ms <- rma(yi = y, sei = s, method = "REML", control = ctl)
  hk <- rma(yi = y, sei = s, method = "REML", test = "knha", control = ctl)
  pr <- predict(ms); tf <- trimfill(ms)
  v <- c(re_est = ms$beta[1], re_se = ms$se, re_tau2 = ms$tau2, re_z = ms$zval, re_p = ms$pval,
         re_cilb = ms$ci.lb, re_ciub = ms$ci.ub, re_I2 = ms$I2, re_H2 = ms$H2,
         pi_lb = pr$pi.lb, pi_ub = pr$pi.ub, hk_se = hk$se, hk_cilb = hk$ci.lb, hk_ciub = hk$ci.ub, hk_p = hk$pval)
  for (g in c(TRUE, FALSE)) {
    m <- rma(yi = y[rows$concordant == g], sei = s[rows$concordant == g], method = "REML", control = ctl)
    v <- c(v, setNames(c(m$beta[1], m$ci.lb, m$ci.ub, m$I2, m$tau2),
                       paste0(if (g) "conc" else "disc", c("_est", "_cilb", "_ciub", "_I2", "_tau2"))))
  }
  # trimfill() refits the filled data without passing on `control`, so refit it here at the tight threshold
  tfr <- rma(yi = tf$yi, vi = tf$vi, method = "REML", control = ctl)
  c(v, taf_k0 = tf$k0, taf_est = tfr$beta[1], taf_se = tfr$se, taf_tau2 = tfr$tau2)
}

checks_C2 <- function(orc, tv) {
  do.call(rbind, lapply(names(tv), function(k) {
    x <- cmp_leaf(k, unname(orc[[k]]), unname(tv[[k]]), 1e-9); x$path <- paste0("tight:", k); x$block <- "C2"; x
  }))
}

# values behind each manuscript key, from a re-run
derive_keys <- function(g, rows) {
  r <- g$r; e <- g$e; s <- g$s; b <- g$b; hc <- e$heterogeneity_by_concordance
  ex <- function(x) exp(unname(x))
  ct <- r$comparison_table
  bc <- ct$RoR[!is.na(ct$RoR) & !ct$Method %in% c("Standard RE", "Hartung-Knapp")]
  fig4 <- ct$RoR[grepl("adjusted|Limit|Bayesian", ct$Method)]
  disc <- rows[!rows$concordant, ]
  pw <- e$power_analysis
  list(re_ror = ex(r$ma_standard$beta[1]), re_p = r$ma_standard$pval, re_i2 = r$ma_standard$I2,
       pi_lo = ex(r$prediction_interval$pi.lb), pi_hi = ex(r$prediction_interval$pi.ub),
       pct_disc_2 = e$concordance_sensitivity$Pct_Discordant[2], pct_conc_2 = 100 * mean(rows$discordance_index < 2),
       n_real = nrow(rows), n_bmc2022 = sum(rows$source == "BMC_2022"), n_bmc2022new = sum(rows$source == "BMC_2022_NEW"),
       re_lo = ex(r$ma_standard$ci.lb), re_hi = ex(r$ma_standard$ci.ub),
       hk_ror = ex(r$ma_hartung_knapp$beta[1]), hk_lo = ex(r$ma_hartung_knapp$ci.lb), hk_hi = ex(r$ma_hartung_knapp$ci.ub),
       pet_ror = ex(r$pet_model$beta[1]), pet_lo = ex(r$pet_model$ci.lb[1]), pet_hi = ex(r$pet_model$ci.ub[1]),
       peese_ror = ex(r$peese_model$beta[1]), peese_lo = ex(r$peese_model$ci.lb[1]), peese_hi = ex(r$peese_model$ci.ub[1]),
       taf_ror = ex(s$trim_and_fill$beta[1]), taf_lo = ex(s$trim_and_fill$ci.lb), taf_hi = ex(s$trim_and_fill$ci.ub),
       taf_k0 = s$trim_and_fill$k0, taf_k0_pct = 100 * s$trim_and_fill$k0 / nrow(rows),
       lim_ror = ex(coef(r$limit_model)[1]), lim_lo = ex(confint(r$limit_model)[1, 1]), lim_hi = ex(confint(r$limit_model)[1, 2]),
       gibbs_ror = b$RoR_mean, gibbs_lo = unname(b$RoR_ci[1]), gibbs_hi = unname(b$RoR_ci[2]),
       median_bc_readme = median(bc), median_bc_fig4 = median(fig4[!is.na(fig4)]),
       bc_min_readme = min(bc), bc_max_readme = max(bc),
       egger_p = r$pet_model$pval[2], re_tau2 = r$ma_standard$tau2,
       n_conc_2 = hc$concordant$n, n_disc_2 = hc$discordant$n,
       conc_ror = ex(hc$concordant$ma$beta[1]), conc_lo = ex(hc$concordant$ma$ci.lb), conc_hi = ex(hc$concordant$ma$ci.ub),
       conc_i2 = hc$concordant$ma$I2,
       disc_ror = ex(hc$discordant$ma$beta[1]), disc_lo = ex(hc$discordant$ma$ci.lb), disc_hi = ex(hc$discordant$ma$ci.ub),
       disc_i2 = hc$discordant$ma$I2,
       `pct_conc_1.5` = 100 * mean(rows$discordance_index < 1.5), `pct_conc_2.5` = 100 * mean(rows$discordance_index < 2.5),
       pct_conc_3 = 100 * mean(rows$discordance_index < 3),
       n_p_025_05 = as.vector(s$p_value_dist)[2],
       power_090 = pw$Power[pw$RoR == 0.90], power_095 = pw$Power[pw$RoR == 0.95],
       pct_disc_under = 100 * mean(disc$ror_log < 0), pct_disc_over = 100 * mean(disc$ror_log > 0),
       pct_same_dir = 100 * mean(sign(rows$pooled_log_or_RCT) == sign(rows$pooled_log_or_Observational)),
       n_sim = 250)   # 307 - 57 rows in the corpus; checked against the corpus in checks_B
}

# numbers that re-run but are produced by a defective or mislabelled step (see DEFECTS in the paper/README)
DEFECT_KEYS <- c(gibbs_ror = "D2 Gibbs tau2 conditional", gibbs_lo = "D2 Gibbs tau2 conditional", gibbs_hi = "D2 Gibbs tau2 conditional",
                 power_090 = "D3 power SE formula", power_095 = "D3 power SE formula",
                 lim_ror = "D4 label: weighted-lm PET, not limit MA", lim_lo = "D4 label", lim_hi = "D4 label",
                 median_bc_readme = "D5 median double-counts PET, includes conjugate FE row, excludes trim-and-fill",
                 median_bc_fig4 = "D5", bc_min_readme = "D5", bc_max_readme = "D5",
                 n_bmc2022 = "D6 source label BMC_2022 described as IMPACT-HTA")

checks_B <- function(ledger, keys, corpus_n) {
  keys$n_sim <- corpus_n - keys$n_real
  do.call(rbind, lapply(seq_len(nrow(ledger)), function(i) {
    L <- ledger[i, ]; val <- keys[[L$key]]
    dfc <- if (L$key %in% names(DEFECT_KEYS)) DEFECT_KEYS[[L$key]] else ""
    if (is.null(val)) return(data.frame(L, rerun = NA, status = "NO SOURCE", defect = dfc))
    half <- 0.5 * 10^(-L$decimals)
    ok <- if (L$kind == "upper") val < L$reported else abs(val - L$reported) <= half + 1e-12
    data.frame(L, rerun = signif(val, 8), status = if (ok) "REPRODUCED" else "NOT REPRODUCED", defect = dfc)
  }))
}
