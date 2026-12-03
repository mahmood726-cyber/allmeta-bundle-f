# Shared helpers: version checks, Pairwise70 extraction (R re-implementation of the app's documented loader rule),
# closed-form DerSimonian-Laird, an independent REML, interval definitions and tolerance helpers.
check_versions <- function() {
  want <- c(R = "4.6.0", metafor = "5.2.1", jsonlite = "2.0.0")
  got <- c(R = paste(R.version$major, R.version$minor, sep = "."),
           metafor = as.character(packageVersion("metafor")), jsonlite = as.character(packageVersion("jsonlite")))
  bad <- names(want)[want != got]
  if (length(bad)) stop("version check FAILED: ", paste(sprintf("%s got %s want %s", bad, got[bad], want[bad]), collapse = "; "))
  invisible(got)
}

TOL <- 1e-9
close_rel <- function(a, r, tol = TOL) {
  if (is.null(a) || length(a) != 1 || is.na(a) || is.null(r) || is.na(r)) return(FALSE)
  if (is.infinite(a) || is.infinite(r)) return(identical(a, r))
  abs(a - r) <= tol * max(1, abs(r))
}
jnum <- function(x) {        # capture JSON writes +-inf / nan as strings
  if (is.null(x)) return(NA_real_)
  if (is.character(x)) return(switch(x, inf = Inf, "-inf" = -Inf, NA_real_))
  as.numeric(x)
}

## ---- extraction: the app loader's rule (src/loader.py), written from its documented behaviour ----
## returns list(kind, reason, review_id, k, yi, sei, scale, n_valid)
extract_review <- function(path) {
  e <- new.env(); nm <- load(path, envir = e); df <- get(nm[1], envir = e)
  names(df) <- gsub(" ", ".", names(df), fixed = TRUE)
  rid <- strsplit(sub("\\.rda$", "", basename(path)), "_")[[1]][1]
  keep <- !is.na(df$Analysis.group) & !is.na(df$Analysis.number)      # pandas groupby drops NA keys
  d <- df[keep, , drop = FALSE]
  if (!nrow(d)) return(list(kind = "no_primary", reason = "no_analysis", review_id = rid, n_valid = 0L))
  key <- unique(d[, c("Analysis.group", "Analysis.number")])
  key <- key[order(key$Analysis.group, key$Analysis.number, method = "radix"), , drop = FALSE]
  pos <- function(x) { x <- suppressWarnings(as.numeric(x)); !is.na(x) & x > 0 }
  key$k <- NA_integer_; key$binary <- NA
  for (j in seq_len(nrow(key))) {
    s <- d[d$Analysis.group == key$Analysis.group[j] & d$Analysis.number == key$Analysis.number[j], , drop = FALSE]
    key$k[j] <- nrow(s); key$binary[j] <- any(pos(s$Experimental.cases))
  }
  cand <- if (any(key$binary)) key[key$binary, , drop = FALSE] else key
  best <- cand[which.max(cand$k), ]                                       # first maximum in sorted key order
  pr <- d[d$Analysis.group == best$Analysis.group & d$Analysis.number == best$Analysis.number, , drop = FALSE]
  if (nrow(pr) < 3) return(list(kind = "no_primary", reason = "primary_rows_lt3", review_id = rid, n_valid = nrow(pr)))
  has_bin <- any(pos(pr$Experimental.cases))
  em <- suppressWarnings(as.numeric(pr$Experimental.mean)); es <- suppressWarnings(as.numeric(pr$Experimental.SD))
  has_cont <- any(!is.na(em) & em != 0) && any(!is.na(es) & es != 0)
  m <- pr$Mean
  scale <- if (has_cont && !has_bin) "difference" else if (has_bin) "ratio" else if (all(m[!is.na(m)] > 0)) "ratio" else "difference"
  mean <- as.numeric(pr$Mean); lo <- as.numeric(pr$CI.start); hi <- as.numeric(pr$CI.end)
  ok <- !is.na(mean) & !is.na(lo) & !is.na(hi)
  if (scale == "ratio") {
    ok <- ok & mean > 0 & lo > 0 & hi > 0
    yi <- log(mean[ok]); sei <- (log(hi[ok]) - log(lo[ok])) / (2 * 1.96)
  } else {
    yi <- mean[ok]; sei <- (hi[ok] - lo[ok]) / (2 * 1.96)
  }
  v <- sei > 0 & is.finite(sei) & is.finite(yi)
  yi <- yi[v]; sei <- sei[v]
  if (length(yi) < 3) return(list(kind = "no_primary", reason = "valid_studies_lt3", review_id = rid, n_valid = length(yi)))
  list(kind = "eligible", review_id = rid, k = length(yi), yi = yi, sei = sei, scale = scale, n_valid = length(yi),
       analysis_name = as.character(pr$Analysis.name[1]))
}

## ---- DerSimonian & Laird (1986), closed form ----
dl <- function(y, v) {
  w <- 1 / v; sw <- sum(w); mfe <- sum(w * y) / sw
  Q <- sum(w * (y - mfe)^2); C <- sw - sum(w^2) / sw; k <- length(y)
  tau2 <- if (C > 0) max(0, (Q - (k - 1)) / C) else 0
  ws <- 1 / (v + tau2)
  list(mu = sum(ws * y) / sum(ws), se = sqrt(1 / sum(ws)), tau2 = tau2, Q = Q, k = k,
       I2 = if (Q > 0) max(0, (Q - (k - 1)) / Q) * 100 else 0)
}

## ---- independent REML: maximise the restricted log-likelihood over tau2 (no metafor) ----
reml_indep <- function(y, v) {
  rll <- function(t) { w <- 1 / (v + t); mu <- sum(w * y) / sum(w)
    -0.5 * (sum(log(v + t)) + log(sum(w)) + sum(w * (y - mu)^2)) }
  up <- 10 * max(var(y), max(v))
  o <- optimize(rll, c(0, up), maximum = TRUE, tol = 1e-12)
  t <- if (rll(0) >= o$objective) 0 else o$maximum
  w <- 1 / (v + t); list(tau2 = t, mu = sum(w * y) / sum(w), se = sqrt(1 / sum(w)))
}

## ---- intervals from (mu, se, tau2, k) ----
z975 <- qnorm(0.975)
pi_t <- function(mu, se, tau2, df) if (df < 1) c(NA_real_, NA_real_) else mu + c(-1, 1) * qt(0.975, df) * sqrt(tau2 + se^2)
ci_z <- function(mu, se) mu + c(-1, 1) * z975 * se
hksj_ci <- function(y, v, mu, tau2) {   # Knapp-Hartung with the max(1, q) floor, qt(k-1)
  k <- length(y); w <- 1 / (v + tau2); q <- sum(w * (y - mu)^2) / (k - 1)
  mu + c(-1, 1) * qt(0.975, k - 1) * sqrt(max(1, q) / sum(w))
}
excl0 <- function(iv) iv[1] > 0 || iv[2] < 0
cls <- function(ci, pi) {
  ce <- excl0(ci); pe <- excl0(pi)
  if (ce && !pe) "FALSE_REASSURANCE" else if (!ce && pe) "HIDDEN_SIGNAL" else if (ce && pe) "CONCORDANT_SIG" else "CONCORDANT_NS"
}
near0 <- function(...) any(abs(c(...)) < 1e-9)
wilson <- function(x, n) { if (n == 0) return(c(NA, NA)); p <- x / n; z <- z975
  c((p + z^2 / (2 * n) - z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2))) / (1 + z^2 / n),
    (p + z^2 / (2 * n) + z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2))) / (1 + z^2 / n)) }
