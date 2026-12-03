# Regression tests for four pipeline defects found in the paper-31 validation (October 2026).
# Run from the repository root:  Rscript tests/test_defects.R
# Each test failed on commit b84f90a and passes after the fixes on this branch.
suppressPackageStartupMessages({ library(metafor); library(dplyr) })
root <- normalizePath(".")
work <- file.path(tempdir(), "p31_defects"); dir.create(work, showWarnings = FALSE)
file.copy(list.files(file.path(root, "data", "processed"), full.names = TRUE), work, overwrite = TRUE)
install.packages <- function(...) stop("no network installs in tests")
owd <- setwd(work)
run <- function(f) capture.output(source(file.path(root, f), local = new.env()), type = "output")
log_an  <- run("code/analysis/ANALYSIS_57_REAL_DATA_ONLY.R")
log_by  <- run("code/analysis/BAYESIAN_MCMC_ANALYSIS.R")
log_sel <- run("code/analysis/FIX_SELECTION_MODELS.R")
log_ed  <- run("code/analysis/EDITORIAL_REVISIONS_ALL.R")
setwd(owd)
fails <- 0
check <- function(name, ok) { cat(sprintf("%-60s %s\n", name, if (isTRUE(ok)) "PASS" else "FAIL")); if (!isTRUE(ok)) fails <<- fails + 1 }

d <- readRDS(file.path(work, "EXPANDED_DATASET_300_COMPARISONS.rds"))
d <- d[!(d$source %in% c("BMC_2024_SIMULATED", "MULTIVALIDATED_SIM")), ]
y <- d$ror_log; v <- d$ror_se^2
re <- rma(y, v, method = "REML")

# T1 selection models: the models fit; the old script crashed while printing coef() (a list for selmodel objects)
s <- readRDS(file.path(work, "SELECTION_MODEL_DIAGNOSTICS.rds"))
check("T1 selection models stored with finite estimates",
      !is.null(s$selection_models) && all(is.finite(sapply(s$selection_models, function(m) if (is.list(m)) m$estimate else NA)[1])))
check("T1 no 'non-numeric argument' crash in selection log", !any(grepl("non-numeric argument", log_sel)))

# T2 Gibbs sampler: tau2 full conditional must be the random-effects one; check against quadrature posterior
b <- readRDS(file.path(work, "BAYESIAN_MCMC_RESULTS.rds"))
mu_g <- seq(-0.6, 0.6, length.out = 601); t2_g <- seq(1e-4, 1.2, length.out = 1200)
lp <- sapply(t2_g, function(t2) {
  sv <- sqrt(v + t2)
  colSums(dnorm(outer(y, mu_g, "-") / sv, log = TRUE) - log(sv)) + dnorm(mu_g, 0, 0.5, log = TRUE) - 3 * log(t2) - 0.1 / t2
})
w <- exp(lp - max(lp)); w <- w / sum(w)
quad_mu <- sum(rowSums(w) * mu_g); quad_tau <- sum(colSums(w) * sqrt(t2_g))
check("T2 Gibbs posterior mean of mu within 0.01 of quadrature", abs(b$posterior_mean - quad_mu) < 0.01)
check("T2 Gibbs posterior mean of tau within 0.02 of quadrature", abs(b$tau_mean - quad_tau) < 0.02)

# T3 power: SE of the pooled estimate is sqrt((mean SE^2 + tau2) / k), not sqrt(mean SE^2 / k + tau2)
e <- readRDS(file.path(work, "EDITORIAL_REVISIONS_RESULTS.rds"))
se_p <- sqrt((mean(d$ror_se)^2 + 0.1258) / 57)
pw <- function(r) pnorm(log(r) / se_p - qnorm(.975)) + pnorm(-log(r) / se_p - qnorm(.975))
check("T3 power at RoR 0.90 uses the correct pooled SE", abs(e$power_analysis$Power[e$power_analysis$RoR == 0.90] - round(100 * pw(0.90), 1)) < 1e-9)

# T4 labels: the weighted lm(y ~ se) is PET with multiplicative dispersion, not Rucker's limit meta-analysis;
#    the closed-form 'Bayesian' row is a fixed-effect conjugate posterior, not the MCMC model
r <- readRDS(file.path(work, "ANALYSIS_57_REAL_ONLY.rds"))
check("T4 no row labelled 'Limit meta-analysis' for the weighted lm", !("Limit meta-analysis" %in% r$comparison_table$Method))
check("T4 conjugate row not labelled plain 'Bayesian'", !("Bayesian" %in% r$comparison_table$Method))

cat(sprintf("\n%d failure(s)\n", fails))
if (fails > 0) quit(status = 1)
