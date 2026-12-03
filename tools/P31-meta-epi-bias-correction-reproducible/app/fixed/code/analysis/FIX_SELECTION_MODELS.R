# DEBUG AND FIX SELECTION MODELS
# Investigating why step function and beta selection models failed
# Date: 2025-11-21

suppressPackageStartupMessages({
  library(metafor)
  library(dplyr)
})

cat("=============================================================\n")
cat("DEBUGGING SELECTION MODELS\n")
cat("=============================================================\n\n")

# Load real data only (N=57)
full_data <- readRDS("EXPANDED_DATASET_300_COMPARISONS.rds")
real_data <- full_data %>%
  filter(!(source %in% c("BMC_2024_SIMULATED", "MULTIVALIDATED_SIM")))

data_sel <- real_data %>%
  select(ror_log, ror_se) %>%
  filter(!is.na(ror_log) & !is.na(ror_se) & is.finite(ror_log) & is.finite(ror_se))

cat("Working with N =", nrow(data_sel), "real comparisons\n\n")

# Standard RE model (needed for selection models)
ma_standard <- rma(yi = ror_log, sei = ror_se, method = "REML", data = data_sel)

cat("Standard RE model:\n")
cat("  Estimate:", round(coef(ma_standard), 3), "\n")
cat("  SE:", round(ma_standard$se, 3), "\n")
cat("  Tau²:", round(ma_standard$tau2, 4), "\n\n")

# ============================================================
# DIAGNOSTIC 1: CHECK DATA STRUCTURE
# ============================================================

cat("DIAGNOSTIC 1: Data Structure Check\n")
cat("-------------------------------------------------------------\n")

# Calculate p-values for each study
data_sel$z_score <- data_sel$ror_log / data_sel$ror_se
data_sel$p_value <- 2 * pnorm(-abs(data_sel$z_score))

cat("P-value distribution:\n")
cat("  p < 0.025:", sum(data_sel$p_value < 0.025), "\n")
cat("  0.025 ≤ p < 0.05:", sum(data_sel$p_value >= 0.025 & data_sel$p_value < 0.05), "\n")
cat("  0.05 ≤ p < 0.5:", sum(data_sel$p_value >= 0.05 & data_sel$p_value < 0.5), "\n")
cat("  p ≥ 0.5:", sum(data_sel$p_value >= 0.5), "\n\n")

# Check for potential issues
cat("Data quality checks:\n")
cat("  Any infinite values:", sum(!is.finite(data_sel$ror_log)) + sum(!is.finite(data_sel$ror_se)), "\n")
cat("  Any zero SEs:", sum(data_sel$ror_se == 0), "\n")
cat("  Any negative SEs:", sum(data_sel$ror_se < 0), "\n")
cat("  SE range:", round(range(data_sel$ror_se), 4), "\n")
cat("  Effect range:", round(range(data_sel$ror_log), 4), "\n\n")

# ============================================================
# ATTEMPT 1: STEP FUNCTION WITH DIFFERENT CUTPOINTS
# ============================================================

cat("ATTEMPT 1: Step Function Selection Model\n")
cat("-------------------------------------------------------------\n\n")

cat("Trying simpler 2-parameter model (0.05, 1.0)...\n")
tryCatch({
  sel_2param <- selmodel(ma_standard, type = "stepfun",
                         steps = c(0.05, 1.0))

  cat("✓ 2-parameter model SUCCESS\n")
  cat("  Adjusted estimate:", round(sel_2param$beta[1], 3), "\n")
  cat("  Adjusted RoR:", round(exp(sel_2param$beta[1]), 3), "\n")
  cat("  95% CI:", round(exp(sel_2param$ci.lb), 3), "to",
      round(exp(sel_2param$ci.ub), 3), "\n")
  cat("  Selection weights:\n")
  cat("    p < 0.05:", round(sel_2param$delta[1], 3), "\n")
    cat("    p ≥ 0.05:", round(sel_2param$delta[2], 3), "\n\n")

  sel_2param_worked <- TRUE
}, error = function(e) {
  cat("✗ 2-parameter model FAILED:", e$message, "\n\n")
  sel_2param_worked <<- FALSE
})

if (!exists("sel_2param_worked") || !sel_2param_worked) {
  cat("Trying with fixed weights...\n")
  tryCatch({
    # Try with one weight fixed
    sel_fixed <- selmodel(ma_standard, type = "stepfun",
                          steps = c(0.05, 1.0),
                          delta = c(1, 0.5))

    cat("✓ Fixed weights model SUCCESS\n")
    cat("  Adjusted estimate:", round(sel_fixed$beta[1], 3), "\n")
    cat("  Adjusted RoR:", round(exp(sel_fixed$beta[1]), 3), "\n\n")

    sel_fixed_worked <- TRUE
  }, error = function(e) {
    cat("✗ Fixed weights model FAILED:", e$message, "\n\n")
    sel_fixed_worked <<- FALSE
  })
}

# ============================================================
# ATTEMPT 2: BETA SELECTION MODEL
# ============================================================

cat("ATTEMPT 2: Beta Selection Model\n")
cat("-------------------------------------------------------------\n\n")

cat("Beta selection model uses smooth function...\n")
tryCatch({
  # Try beta model
  sel_beta <- selmodel(ma_standard, type = "beta")

  cat("✓ Beta model SUCCESS\n")
  cat("  Adjusted estimate:", round(sel_beta$beta[1], 3), "\n")
  cat("  Adjusted RoR:", round(exp(sel_beta$beta[1]), 3), "\n")
  cat("  95% CI:", round(exp(sel_beta$ci.lb), 3), "to",
      round(exp(sel_beta$ci.ub), 3), "\n")
  cat("  Beta parameters:\n")
  cat("    delta1:", round(sel_beta$delta[1], 3), "\n")
  cat("    delta2:", round(sel_beta$delta[2], 3), "\n\n")

  sel_beta_worked <- TRUE
}, error = function(e) {
  cat("✗ Beta model FAILED:", e$message, "\n\n")
  sel_beta_worked <<- FALSE
})

# ============================================================
# ATTEMPT 3: DIFFERENT STEP CONFIGURATIONS
# ============================================================

cat("ATTEMPT 3: Testing Multiple Step Configurations\n")
cat("-------------------------------------------------------------\n\n")

step_configs <- list(
  c(0.05),
  c(0.025, 0.5),
  c(0.1, 1.0),
  c(0.025, 0.1, 1.0)
)

sel_steps <- list()
for (i in seq_along(step_configs)) {
  steps <- step_configs[[i]]
  cat("Testing steps:", paste(steps, collapse=", "), "\n")

  tryCatch({
    sel_test <- selmodel(ma_standard, type = "stepfun", steps = steps,
                         verbose = FALSE)

    cat("  ✓ SUCCESS - RoR:", round(exp(sel_test$beta[1]), 3), "\n\n")
    sel_steps[[paste(steps, collapse = ",")]] <- sel_test
  }, error = function(e) {
    cat("  ✗ FAILED:", e$message, "\n\n")
  })
}

# ============================================================
# ALTERNATIVE: TRIM-AND-FILL
# ============================================================

cat("ALTERNATIVE METHOD: Trim-and-Fill\n")
cat("-------------------------------------------------------------\n\n")

cat("Trim-and-fill is simpler and more robust...\n")
tryCatch({
  taf_model <- trimfill(ma_standard)

  cat("✓ Trim-and-fill SUCCESS\n")
  cat("  Number of studies trimmed:", taf_model$k0, "\n")
  cat("  Adjusted estimate:", round(coef(taf_model), 3), "\n")
  cat("  Adjusted RoR:", round(exp(coef(taf_model)), 3), "\n")
  cat("  95% CI:", round(exp(taf_model$ci.lb), 3), "to",
      round(exp(taf_model$ci.ub), 3), "\n\n")

  taf_worked <- TRUE
}, error = function(e) {
  cat("✗ Trim-and-fill FAILED:", e$message, "\n\n")
  taf_worked <<- FALSE
})

# ============================================================
# SUMMARY OF SELECTION MODEL FITS
# ============================================================
# Before October 2026 this section stated that every selection model had failed. The models
# fitted; the script crashed while printing round(coef(x)), because coef() of a selmodel object
# is a list (beta, delta). The summary is now computed from the fits themselves.

sel_fit_summary <- function(m) list(
  estimate = m$beta[1], se = m$se, ci.lb = m$ci.lb, ci.ub = m$ci.ub,
  RoR = exp(m$beta[1]), RoR.ci = exp(c(m$ci.lb, m$ci.ub)),
  delta = m$delta, LRT = m$LRT, LRTp = m$LRTp, tau2 = m$tau2, steps = m$steps)

selection_models <- list()
if (exists("sel_2param")) selection_models[["stepfun 0.05,1"]] <- sel_fit_summary(sel_2param)
if (exists("sel_beta")) selection_models[["beta"]] <- sel_fit_summary(sel_beta)
for (nm in names(sel_steps)) selection_models[[paste("stepfun", nm)]] <- sel_fit_summary(sel_steps[[nm]])

cat("=============================================================
")
cat("SELECTION MODEL RESULTS
")
cat("=============================================================

")
cat(sprintf("%-26s %8s %18s %10s
", "Model", "RoR", "95% CI", "LRT p"))
for (nm in names(selection_models)) {
  m <- selection_models[[nm]]
  cat(sprintf("%-26s %8.3f %8.3f to %6.3f %10.4f
", nm, m$RoR, m$RoR.ci[1], m$RoR.ci[2], m$LRTp))
}
cat("
Fitted:", length(selection_models), "selection model(s).

")

# Save results
save_results <- list(
  n = nrow(data_sel),
  p_value_dist = table(cut(data_sel$p_value, breaks = c(0, 0.025, 0.05, 0.5, 1))),
  ma_standard = ma_standard,
  selection_models = selection_models
)

if (exists("taf_model")) {
  save_results$trim_and_fill <- taf_model
}

saveRDS(save_results, "SELECTION_MODEL_DIAGNOSTICS.rds")

cat("✓ Diagnostic results saved\n\n")

cat("=============================================================\n")
cat("SELECTION MODEL DIAGNOSTICS COMPLETE\n")
cat("=============================================================\n")
