# Run the repository's own R pipeline from a clean snapshot, exactly as its README instructs
# (one R session, working directory = data/processed, scripts sourced in README order).
#   Rscript run_pipeline.R <snapshot_dir> <out_dir>
# Fail-closed version checks. install.packages is replaced by a stub that refuses (no network installs);
# with brms/rstan absent the Bayesian script takes its documented Gibbs branch.
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 2)
snap <- normalizePath(args[1], mustWork = TRUE)
out  <- args[2]

need <- c(R = "4.6.0", metafor = "5.2.1")
if (paste(R.version$major, R.version$minor, sep = ".") != need[["R"]])
  stop("FAIL-CLOSED: R ", R.version.string, " != ", need[["R"]])
if (as.character(packageVersion("metafor")) != need[["metafor"]])
  stop("FAIL-CLOSED: metafor ", packageVersion("metafor"), " != ", need[["metafor"]])
for (p in c("brms", "rstan"))
  if (requireNamespace(p, quietly = TRUE)) stop("FAIL-CLOSED: ", p, " is installed; the Gibbs branch would not run")

dir.create(out, recursive = TRUE, showWarnings = FALSE)
out <- normalizePath(out)
src <- file.path(snap, "data", "processed")
ok <- file.copy(list.files(src, full.names = TRUE), out, overwrite = TRUE)
stopifnot(all(ok))

install.packages <- function(...) stop("network install refused by validation harness")
assign("install.packages", install.packages, envir = globalenv())

scripts <- c(analysis  = "code/analysis/ANALYSIS_57_REAL_DATA_ONLY.R",
             bayes     = "code/analysis/BAYESIAN_MCMC_ANALYSIS.R",
             selection = "code/analysis/FIX_SELECTION_MODELS.R",
             editorial = "code/analysis/EDITORIAL_REVISIONS_ALL.R",
             figures   = "code/figures/GENERATE_FIGURES.R")
setwd(out)
status <- character()
for (.step in names(scripts)) {
  logf <- file.path(out, paste0("log_", .step, ".txt"))
  con <- file(logf, open = "wt", encoding = "UTF-8")
  sink(con); sink(con, type = "message")
  res <- tryCatch({ source(file.path(snap, scripts[[.step]]), echo = FALSE, encoding = "UTF-8"); "OK" },
                  error = function(e) paste("ERROR:", conditionMessage(e)))
  sink(type = "message"); sink(); close(con)
  status[.step] <- res
  cat(sprintf("%-10s %s\n", .step, res))
}
writeLines(c(sprintf("R %s; metafor %s; dplyr %s", R.version.string, packageVersion("metafor"), packageVersion("dplyr")),
             sprintf("%s: %s", names(status), status)), file.path(out, "run_status.txt"))
if (any(status != "OK")) quit(status = 1)
