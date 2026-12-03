# PREREG A4: per (review file, Analysis.number) group, the number of distinct Analysis.group (Cochrane comparison) values.
# Rscript --no-environ analysis/ngrp.R <data_dir> <per_group_csv (work/, not committed)> <summary_csv>
# The summary gives the groups of the pre-registered unit that merge comparisons and the unit-B count they imply.
args <- commandArgs(TRUE)
d <- args[1]
fs <- sort(list.files(d, pattern = "[.]rda$", full.names = TRUE))
out <- list()
for (f in fs) {
  e <- new.env(); nm <- load(f, envir = e); df <- get(nm[1], envir = e)
  rid <- sub("[.]rda$", "", basename(f))
  df <- df[!is.na(df$Analysis.number), , drop = FALSE]
  for (an in sort(unique(df$Analysis.number))) {
    s <- df[df$Analysis.number == an, , drop = FALSE]
    ng <- if ("Analysis.group" %in% names(s)) length(unique(s$Analysis.group)) else 1L
    out[[length(out) + 1]] <- data.frame(ma_id = sprintf("%s__A%d", rid, as.integer(an)), k = nrow(s), ngrp = ng)
  }
}
o <- do.call(rbind, out)
write.csv(o, args[2], row.names = FALSE)
sm <- data.frame(files = length(fs), groups_unitA = nrow(o), merged_gt1_comparison = sum(o$ngrp > 1),
                 single_comparison = sum(o$ngrp == 1), units_unitB = sum(o$ngrp))
write.csv(sm, args[3], row.names = FALSE)
cat("ngrp: files", sm$files, "groups", sm$groups_unitA, "gt1", sm$merged_gt1_comparison, "single", sm$single_comparison,
    "units", sm$units_unitB, "\n")
