# Describe the committed corpus and the committed result objects (no analysis). Rscript inspect_corpus.R <snapshot_dir>
args <- commandArgs(trailingOnly = TRUE); snap <- args[1]
options(width = 200)
d <- readRDS(file.path(snap, "data/processed/EXPANDED_DATASET_300_COMPARISONS.rds"))
cat("class:", class(d), " dim:", dim(d), "\n"); str(d, list.len = 200)
cat("\nsource table:\n"); print(table(d$source, useNA = "ifany"))
real <- d[!(d$source %in% c("BMC_2024_SIMULATED", "MULTIVALIDATED_SIM")), ]
cat("\nREAL rows:", nrow(real), "\n"); print(as.data.frame(real), digits = 6)
cat("\nattributes:\n"); print(names(attributes(d)))
for (f in c("ANALYSIS_57_REAL_ONLY", "BAYESIAN_MCMC_RESULTS", "SELECTION_MODEL_DIAGNOSTICS", "EDITORIAL_REVISIONS_RESULTS")) {
  r <- readRDS(file.path(snap, "results", paste0(f, ".rds")))
  cat("\n=====", f, "=====\n"); str(r, max.level = 1)
}
