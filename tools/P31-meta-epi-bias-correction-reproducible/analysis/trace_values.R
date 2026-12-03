# Dump, at full precision, every value quoted in paper31.md from the final run files.
#   Rscript --no-environ trace_values.R <original_run_dir> <fixed_run_dir> <out_csv>
suppressPackageStartupMessages(library(metafor))
a <- commandArgs(trailingOnly = TRUE); O <- a[1]; F <- a[2]
ro <- readRDS(file.path(O, "ANALYSIS_57_REAL_ONLY.rds")); so <- readRDS(file.path(O, "SELECTION_MODEL_DIAGNOSTICS.rds"))
bo <- readRDS(file.path(O, "BAYESIAN_MCMC_RESULTS.rds")); eo <- readRDS(file.path(O, "EDITORIAL_REVISIONS_RESULTS.rds"))
rf <- readRDS(file.path(F, "ANALYSIS_57_REAL_ONLY.rds")); sf <- readRDS(file.path(F, "SELECTION_MODEL_DIAGNOSTICS.rds"))
bf <- readRDS(file.path(F, "BAYESIAN_MCMC_RESULTS.rds")); ef <- readRDS(file.path(F, "EDITORIAL_REVISIONS_RESULTS.rds"))
d <- readRDS(file.path(O, "EXPANDED_DATASET_300_COMPARISONS.rds"))
ms <- ro$ma_standard; st <- sf$selection_models
stp <- st[grepl("^stepfun", names(st))]
v <- list(
  corpus_rows = nrow(d), real_rows = ms$k,
  re_ror = exp(ms$beta[1]), re_ci_lb = exp(ms$ci.lb), re_ci_ub = exp(ms$ci.ub), re_I2 = ms$I2, re_tau2 = ms$tau2, re_tau = sqrt(ms$tau2),
  pi_lb = exp(ro$prediction_interval$pi.lb), pi_ub = exp(ro$prediction_interval$pi.ub), egger_p = ro$pet_model$pval[2],
  pet_ror = exp(ro$pet_model$beta[1]), peese_ror = exp(ro$peese_model$beta[1]), taf_ror = exp(so$trim_and_fill$beta[1]),
  taf_k0 = so$trim_and_fill$k0, median_bc_original = median(ro$comparison_table$RoR[3:6]),
  orig_gibbs_ror = bo$RoR_mean, orig_gibbs_tau_mean = bo$tau_mean,
  orig_power_090 = eo$power_analysis$Power[eo$power_analysis$RoR == 0.90],
  fixed_power_090 = ef$power_analysis$Power[ef$power_analysis$RoR == 0.90],
  fixed_gibbs_ror = bf$RoR_mean, fixed_gibbs_lo = unname(bf$RoR_ci[1]), fixed_gibbs_hi = unname(bf$RoR_ci[2]),
  fixed_gibbs_mu = bf$posterior_mean, fixed_gibbs_tau_mean = bf$tau_mean,
  n_selection_models_fitted = length(st),
  sel_step_ror_min = min(sapply(stp, `[[`, "RoR")), sel_step_ror_max = max(sapply(stp, `[[`, "RoR")),
  sel_step_lrtp_min = min(sapply(stp, `[[`, "LRTp")), sel_step_lrtp_max = max(sapply(stp, `[[`, "LRTp")),
  sel_beta_ror = st$beta$RoR, sel_beta_lrtp = st$beta$LRTp,
  bc_funnel_min = min(exp(c(ro$pet_model$beta[1], ro$peese_model$beta[1], so$trim_and_fill$beta[1]))),
  bc_funnel_max = max(exp(c(ro$pet_model$beta[1], ro$peese_model$beta[1], so$trim_and_fill$beta[1]))))
out <- data.frame(key = names(v), value = formatC(unlist(v), digits = 12, format = "g"))
write.csv(out, a[3], row.names = FALSE); print(out, row.names = FALSE)
