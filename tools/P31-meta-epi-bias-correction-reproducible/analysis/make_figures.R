# Figures for paper 31, TIFF (LZW, RGB, 300 dpi), drawn from a pipeline run's own result files.
#   Rscript --no-environ make_figures.R <fixed_run_dir> <ledger_reported.csv> <out_dir>
suppressPackageStartupMessages(library(metafor))
a <- commandArgs(trailingOnly = TRUE); run <- a[1]; led <- read.csv(a[2], stringsAsFactors = FALSE); out <- a[3]
dir.create(out, showWarnings = FALSE, recursive = TRUE)
BLUE <- "#2a78d6"; ORANGE <- "#eb6834"; INK <- "#0b0b0b"; INK2 <- "#52514e"   # validated pair (dataviz validator, light)
r <- readRDS(file.path(run, "ANALYSIS_57_REAL_ONLY.rds")); s <- readRDS(file.path(run, "SELECTION_MODEL_DIAGNOSTICS.rds"))
b <- readRDS(file.path(run, "BAYESIAN_MCMC_RESULTS.rds"))
d <- readRDS(file.path(run, "EXPANDED_DATASET_300_COMPARISONS.rds"))
d <- as.data.frame(d[!(d$source %in% c("BMC_2024_SIMULATED", "MULTIVALIDATED_SIM")), ])
ma <- r$ma_standard; pred <- r$prediction_interval

# Figure 1: the pipeline's own forest() call (GENERATE_FIGURES.R), redrawn at 300 dpi; colours swapped to the validated
# pair and labels taken from the corpus ids; the status column keeps identity readable without colour.
tiff(file.path(out, "Figure1.tif"), width = 7, height = 11.5, units = "in", res = 300, compression = "lzw", type = "cairo")
par(mar = c(4, 2, 1, 1), family = "sans")
forest(ma, xlim = c(-4.2, 3.4), at = log(c(0.25, 0.5, 1, 2, 4)), atransf = exp,
       xlab = "Ratio of odds ratios (observational / RCT), log scale",
       slab = d$global_ma_id, ilab = ifelse(d$concordant, "Concordant", "Discordant"), ilab.xpos = -2.2, ilab.pos = 4,
       header = c("Comparison (corpus id)", "RoR [95% CI]"), colout = ifelse(d$concordant, BLUE, ORANGE),
       psize = 0.9, cex = 0.62, addpred = TRUE, refline = 0)
text(-2.2, ma$k + 2, "DI status", pos = 4, cex = 0.62, font = 2)
dev.off()

# Figure 2: estimate by method, as stated in the README vs the corrected pipeline re-run (one log axis)
gv <- function(key) led$reported[led$key == key][1]
ex <- function(x) exp(unname(x))
st <- s$selection_models[["stepfun 0.05,1"]]
meth <- c("Random effects (REML, Wald)", "Hartung-Knapp", "PET (rma, FE)", "PEESE (rma, FE)", "Trim-and-fill",
          "README 'limit MA' = weighted-lm PET", "Bayesian random effects (MCMC)", "Step-function selection model (p < .05)")
corr <- rbind(c(ex(ma$beta), ex(ma$ci.lb), ex(ma$ci.ub)),
              c(ex(r$ma_hartung_knapp$beta), ex(r$ma_hartung_knapp$ci.lb), ex(r$ma_hartung_knapp$ci.ub)),
              c(ex(r$pet_model$beta[1]), ex(r$pet_model$ci.lb[1]), ex(r$pet_model$ci.ub[1])),
              c(ex(r$peese_model$beta[1]), ex(r$peese_model$ci.lb[1]), ex(r$peese_model$ci.ub[1])),
              c(ex(s$trim_and_fill$beta), ex(s$trim_and_fill$ci.lb), ex(s$trim_and_fill$ci.ub)),
              c(ex(coef(r$limit_model)[1]), ex(confint(r$limit_model)[1, ])),
              c(b$RoR_mean, unname(b$RoR_ci)),
              c(st$RoR, st$RoR.ci))
rep_ <- rbind(c(gv("re_ror"), gv("re_lo"), gv("re_hi")), c(gv("hk_ror"), gv("hk_lo"), gv("hk_hi")),
              c(gv("pet_ror"), gv("pet_lo"), gv("pet_hi")), c(gv("peese_ror"), gv("peese_lo"), gv("peese_hi")),
              c(gv("taf_ror"), gv("taf_lo"), gv("taf_hi")), c(gv("lim_ror"), gv("lim_lo"), gv("lim_hi")),
              c(gv("gibbs_ror"), gv("gibbs_lo"), gv("gibbs_hi")), c(NA, NA, NA))
write.csv(data.frame(method = meth, readme = rep_, corrected = corr), file.path(out, "Figure2_data.csv"), row.names = FALSE)

tiff(file.path(out, "Figure2.tif"), width = 7, height = 4.6, units = "in", res = 300, compression = "lzw", type = "cairo")
par(mar = c(4, 15.5, 2.2, 1), family = "sans", col.axis = INK2, fg = INK2)
k <- length(meth); yy <- rev(seq_len(k)); off <- 0.17
plot(NA, xlim = log(c(0.5, 2.1)), ylim = c(0.5, k + 0.5), log = "", axes = FALSE, xlab = "", ylab = "")
abline(v = 0, col = "#c3c2b7", lwd = 1)
axis(1, at = log(c(0.5, 0.75, 1, 1.5, 2)), labels = c("0.5", "0.75", "1", "1.5", "2"), cex.axis = 0.8, lwd = 0.8)
mtext("Ratio of odds ratios (observational / RCT), log scale", 1, line = 2.4, cex = 0.8, col = INK)
axis(2, at = yy, labels = meth, las = 1, tick = FALSE, cex.axis = 0.72, col.axis = INK)
seg <- function(m, y, col, pch) {
  ok <- !is.na(m[, 1])
  segments(log(m[ok, 2]), y[ok], log(m[ok, 3]), y[ok], col = col, lwd = 2)
  points(log(m[ok, 1]), y[ok], pch = pch, bg = col, col = "#fcfcfb", cex = 1.25, lwd = 1.2)
}
seg(rep_, yy + off, ORANGE, 21); seg(corr, yy - off, BLUE, 22)
text(log(0.52), yy[k] + off, "reported as 'failed'", pos = 4, cex = 0.62, col = INK2)
legend("top", inset = c(0, -0.11), xpd = TRUE, horiz = TRUE, bty = "n", cex = 0.68, text.col = INK,
       legend = c("As stated in the repository README", "Corrected pipeline, clean re-run"),
       pch = c(21, 22), pt.bg = c(ORANGE, BLUE), col = "#fcfcfb", lwd = 2, lty = 1, seg.len = 1.2, pt.cex = 1.2)
dev.off()
cat("figures written to", out, "\n")
