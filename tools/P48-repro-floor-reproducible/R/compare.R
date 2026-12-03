# G1 (app vs oracle), G2 (headline provenance), G3/D2 (oracle headline, display agreement). Sourced by validate.R.

read_app <- function(path) {
  a <- read.csv(path, colClasses = "character", check.names = FALSE)
  tonum <- function(x) { y <- tolower(trimws(x)); out <- suppressWarnings(as.numeric(x))
    out[y %in% c("nan", "-nan")] <- NaN; out[y == "inf"] <- Inf; out[y == "-inf"] <- -Inf; out }
  for (v in c("truth_pooled", "rounded_pooled", "delta")) a[[v]] <- tonum(a[[v]])
  for (v in c("k", "declared_dp", "analysis_number")) a[[v]] <- as.integer(a[[v]])
  for (v in c("exceeds_fixed", "exceeds_adaptive")) {
    stopifnot(all(a[[v]] %in% c("True", "False"))); a[[v]] <- a[[v]] == "True" }
  a
}
read_oracle <- function(path) {
  o <- read.csv(path, stringsAsFactors = FALSE, na.strings = "NA")
  o$truth_reason[is.na(o$truth_reason)] <- ""; o$rounded_reason[is.na(o$rounded_reason)] <- ""
  o
}
# PREREG A3 (post hoc): a classification disagreement is scored as agreement when the oracle |delta| lies within
# 1e-9 x max(1,|delta|) of the threshold, i.e. when the numeric tolerance itself cannot decide the side.
near <- function(delta, thr) !is.na(delta) & abs(abs(delta) - thr) <= 1e-9 * pmax(1, abs(delta))
key <- function(d) paste(d$ma_id, d$scenario, d$rounding_mode, sep = "|")

g1 <- function(app, orc, tol = 1e-9, boundary = FALSE) {
  ka <- key(app); ko <- key(orc)
  if (anyDuplicated(ka) || anyDuplicated(ko)) stop("duplicate keys")
  common <- intersect(ko, ka)
  A <- app[match(common, ka), ]; O <- orc[match(common, ko), ]
  numchk <- function(a, r) { ua <- is.na(a); ur <- is.na(r)
    ifelse(ua & ur, TRUE, ifelse(ua | ur, FALSE, abs(a - r) <= tol * pmax(1, abs(r)))) }
  res <- list(
    truth_pooled = numchk(A$truth_pooled, O$truth_pooled),
    rounded_pooled = numchk(A$rounded_pooled, O$rounded_pooled),
    delta = numchk(A$delta, O$delta),
    exceeds_fixed = A$exceeds_fixed == O$exceeds_fixed | (boundary & near(O$delta, 0.005)),
    exceeds_adaptive = A$exceeds_adaptive == O$exceeds_adaptive | (boundary & near(O$delta, 0.5 * 10^(-O$declared_dp))),
    declared_dp = A$declared_dp == O$declared_dp,
    k = A$k == O$k,
    data_type = A$data_type == O$data_type)
  missing <- setdiff(ko, ka); extra <- setdiff(ka, ko)
  summ <- data.frame(quantity = c(names(res), "coverage_missing_or_extra_key"),
                     n = c(sapply(res, length), length(missing) + length(extra)),
                     passed = c(sapply(res, sum), 0L))
  summ <- rbind(summ, data.frame(quantity = "TOTAL", n = sum(summ$n), passed = sum(summ$passed)))
  fl <- list()
  for (q in names(res)) { bad <- which(!res[[q]]); if (length(bad))
    fl[[q]] <- data.frame(ma_id = A$ma_id[bad], scenario = A$scenario[bad], rounding_mode = A$rounding_mode[bad],
                          quantity = q, app = as.character(A[[q]][bad]), oracle = as.character(O[[q]][bad]),
                          oracle_reason = ifelse(O$rounded_reason[bad] != "", O$rounded_reason[bad], O$truth_reason[bad]),
                          stringsAsFactors = FALSE) }
  if (length(missing)) fl$missing <- data.frame(ma_id = missing, scenario = "", rounding_mode = "", quantity = "missing key",
                                                app = "", oracle = "", oracle_reason = "")
  if (length(extra)) fl$extra <- data.frame(ma_id = extra, scenario = "", rounding_mode = "", quantity = "extra key",
                                            app = "", oracle = "", oracle_reason = "")
  fails <- if (length(fl)) do.call(rbind, fl) else data.frame()
  list(summary = summ, failures = fails, pass = summ$passed[nrow(summ)] == summ$n[nrow(summ)])
}

wilson <- function(x, n, z = qnorm(0.975)) { p <- x / n; c0 <- p + z^2 / (2 * n); h <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2))
  c((c0 - h) / (1 + z^2 / n), (c0 + h) / (1 + z^2 / n)) }

headline <- function(d) {
  f <- d[d$scenario == "forest_plot_extraction" & d$rounding_mode == "adaptive", ]
  pct <- function(x) round(100 * mean(x), 1)
  out <- list(MAs = length(unique(d$ma_id)), reviews = length(unique(d$review_id)), rows = nrow(d), focus_rows = nrow(f),
              fixed_failures = sum(f$exceeds_fixed), adaptive_failures = sum(f$exceeds_adaptive),
              fixed_pct = pct(f$exceeds_fixed), adaptive_pct = pct(f$exceeds_adaptive))
  for (t in c("binary", "continuous", "giv")) { g <- f[f$data_type == t, ]
    out[[paste0("n_", t)]] <- nrow(g); out[[paste0("fixed_failures_", t)]] <- sum(g$exceeds_fixed)
    out[[paste0("fixed_pct_", t)]] <- pct(g$exceeds_fixed) }
  out$undefined_focus <- sum(is.na(f$delta))
  out$fail_by_threshold_only <- sum(!is.na(f$delta) & abs(f$delta) >= 0.005)
  out$exact_threshold_ties <- sum(!is.na(f$delta) & abs(f$delta) == 0.005)
  out$near_threshold_all_rows <- sum(near(d$delta, 0.005) | near(d$delta, 0.5 * 10^(-d$declared_dp)))
  out
}

d2 <- function(d) {
  f <- d[d$scenario == "forest_plot_extraction" & d$rounding_mode == "adaptive" & !is.na(d$delta), ]
  dis <- sprintf("%.2f", f$truth_pooled) != sprintf("%.2f", f$rounded_pooled)
  b <- f$data_type == "binary"
  disOR <- sprintf("%.2f", exp(f$truth_pooled[b])) != sprintf("%.2f", exp(f$rounded_pooled[b]))
  mk <- function(lbl, x) { ci <- wilson(sum(x), length(x))
    data.frame(stratum = lbl, n = length(x), disagree = sum(x), pct = round(100 * mean(x), 2),
               lo = round(100 * ci[1], 2), hi = round(100 * ci[2], 2)) }
  rbind(mk("all (analysis scale)", dis), mk("binary (log OR scale)", dis[b]),
        mk("binary (OR scale)", disOR), mk("continuous (MD)", dis[f$data_type == "continuous"]),
        mk("giv", dis[f$data_type == "giv"]))
}
