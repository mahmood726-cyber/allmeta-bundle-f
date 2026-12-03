# PREREG A4: why the original tool leaves a pooled value undefined on unit B. For every focus row (scenario B, adaptive)
# of the original app's unit-B capture with an undefined delta, count the study rows with a missing input, an arm size
# <= 0, or events > arm size (binary).
# Rscript --no-environ analysis/p48_und10.R <data_dir> <unitB atlas-original.csv> <out_csv>
# Writes counts per meta-analysis id only; no per-study or pooled value.
args <- commandArgs(TRUE)
d <- args[1]
ap <- read.csv(args[2], stringsAsFactors = FALSE)
f <- ap[ap$scenario == "forest_plot_extraction" & ap$rounding_mode == "adaptive", ]
ids <- sort(f$ma_id[is.na(suppressWarnings(as.numeric(f$delta)))])
bin <- c("Experimental.cases", "Experimental.N", "Control.cases", "Control.N")
con <- c("Experimental.mean", "Experimental.SD", "Experimental.N", "Control.mean", "Control.SD", "Control.N")
out <- list()
for (id in ids) {
  rid <- sub("__G.*$", "", id)
  ga <- regmatches(id, regexec("__G([0-9]+)[.]A([0-9]+)$", id))[[1]]
  if (length(ga) != 3) stop("not a unit-B id: ", id)
  g <- as.integer(ga[2]); a <- as.integer(ga[3])
  e <- new.env(); nm <- load(file.path(d, paste0(rid, ".rda")), envir = e); df <- get(nm[1], e)
  s <- df[!is.na(df$Analysis.number) & df$Analysis.group == g & df$Analysis.number == a, ]
  isb <- any(!is.na(s$Experimental.cases))
  x <- s[, if (isb) bin else con]
  na <- rowSums(is.na(x)) > 0
  nle0 <- !is.na(x$Experimental.N) & !is.na(x$Control.N) & (x$Experimental.N <= 0 | x$Control.N <= 0)
  ev <- if (isb) !na & (x$Experimental.cases > x$Experimental.N | x$Control.cases > x$Control.N) else rep(FALSE, nrow(x))
  out[[length(out) + 1]] <- data.frame(ma_id = id, type = if (isb) "binary" else "continuous", k = nrow(s),
                                       rows_missing_input = sum(na), rows_size_le0 = sum(nle0), rows_events_gt_size = sum(ev))
}
o <- if (length(out)) do.call(rbind, out) else
  data.frame(ma_id = character(0), type = character(0), k = integer(0), rows_missing_input = integer(0),
             rows_size_le0 = integer(0), rows_events_gt_size = integer(0))
write.csv(o, args[3], row.names = FALSE)
cat("undefined (original, unit B, focus):", nrow(o), "; with a size <= 0 row", sum(o$rows_size_le0 > 0),
    "; with an events > size row", sum(o$rows_events_gt_size > 0), "\n")
