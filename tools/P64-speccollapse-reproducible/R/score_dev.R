# Development scoring only (no rebuild, no planted defects): prints per-engine counts and a failure breakdown.
source("R/common.R"); source("R/compare.R")
ref <- read_json_list("refs/oracle.json")
v <- commandArgs(TRUE)[1]
for (e in names(ENGINES)) {
  f <- sprintf("captured/%s_%s.json", e, v); if (!file.exists(f)) { cat("missing", f, "\n"); next }
  d <- score_engine(e, read_json_list(f)$items, ref)
  cat(sprintf("%s %s: %d/%d\n", v, e, sum(d$pass), nrow(d)))
  b <- d[!d$pass, ]
  if (nrow(b)) {
    b$kind <- ifelse(grepl("^spec_", b$quantity), paste(b$quantity, ifelse(grepl("tf", b$label), "tf", "raw"), ifelse(grepl("HKSJ", b$label), "HKSJ", "Wald"), ifelse(grepl("REML", b$label), "REML", "other")), b$quantity)
    print(sapply(split(b$normdiff, b$kind), function(x) sprintf("n=%d max=%.3g", length(x), max(x))))
  }
  write.csv(b, sprintf("results/dev_fail_%s_%s.csv", e, v), row.names = FALSE)
}
