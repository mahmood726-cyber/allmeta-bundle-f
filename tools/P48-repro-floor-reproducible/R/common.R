# Shared helpers for the P48 oracle (see PREREG.md section 3).
suppressPackageStartupMessages({ library(metafor); library(jsonlite) })


# Rounding definition declared by the app ("half-even"): numpy np.round algorithm.
r_app <- function(x, d) if (d == 0) round(x) else round(x * 10^d) / 10^d

# Data-type rule of MetaAudit detect_data_type, re-implemented.
BIN <- c("Experimental.cases", "Experimental.N", "Control.cases", "Control.N")
CON <- c("Experimental.mean", "Experimental.SD", "Experimental.N", "Control.mean", "Control.SD", "Control.N")
GIV <- c("GIV.Mean", "GIV.SE")
detect_type <- function(df) {
  cn <- names(df)
  hb <- all(BIN %in% cn) && any(!is.na(df[["Experimental.cases"]]))
  hc <- all(CON %in% cn) && any(!is.na(df[["Experimental.mean"]]))
  hg <- all(GIV %in% cn) && any(!is.na(df[["GIV.Mean"]]))
  if (hb) return("binary"); if (hc) return("continuous"); if (hg) return("giv")
  if (all(BIN %in% cn)) return("binary"); if (all(CON %in% cn)) return("continuous"); "giv"
}

adaptive_dp <- function(type, scen) if (scen == "B") 2L else switch(type, binary = 0L, continuous = 1L, giv = 2L)

num <- function(x) as.numeric(x)

# Per-study yi/vi from (possibly rounded) raw inputs. Returns list(yi, vi) with NA for invalid studies.
yivi_raw <- function(type, s) {
  k <- length(s[[1]])
  yi <- rep(NA_real_, k); vi <- rep(NA_real_, k)
  if (type == "binary") {
    ai <- s$ai; n1 <- s$n1; ci <- s$ci; n2 <- s$n2
    ok <- !is.na(ai) & !is.na(n1) & !is.na(ci) & !is.na(n2) & ai >= 0 & ci >= 0 & ai <= n1 & ci <= n2
    if (any(ok)) {
      e <- suppressWarnings(escalc("OR", ai = ai[ok], n1i = n1[ok], ci = ci[ok], n2i = n2[ok],
                                   add = 1/2, to = "only0", drop00 = FALSE))
      yi[ok] <- as.numeric(e$yi); vi[ok] <- as.numeric(e$vi)
    }
  } else if (type == "continuous") {
    # PREREG A1: escalc refuses the whole call when any group size is <= 0. A study with n <= 0 in an arm has
    # infinite (or undefined) sampling variance, i.e. weight 0 under rma, so it is omitted here study by study.
    ok <- !is.na(s$n1) & !is.na(s$n2) & s$n1 > 0 & s$n2 > 0
    if (any(ok)) {
      e <- suppressWarnings(escalc("MD", m1i = s$m1[ok], sd1i = s$sd1[ok], n1i = s$n1[ok], m2i = s$m2[ok],
                                   sd2i = s$sd2[ok], n2i = s$n2[ok]))
      yi[ok] <- as.numeric(e$yi); vi[ok] <- as.numeric(e$vi)
    }
  } else {
    yi <- s$y; vi <- s$se^2
  }
  list(yi = yi, vi = vi)
}

# Closed forms for self-check S2.
yivi_closed <- function(type, s) {
  if (type == "binary") {
    a <- s$ai; b <- s$n1 - s$ai; c <- s$ci; d <- s$n2 - s$ci
    cc <- (a == 0 | b == 0 | c == 0 | d == 0)
    a <- a + 0.5 * cc; b <- b + 0.5 * cc; c <- c + 0.5 * cc; d <- d + 0.5 * cc
    list(yi = log(a * d / (b * c)), vi = 1/a + 1/b + 1/c + 1/d)
  } else if (type == "continuous") {
    list(yi = s$m1 - s$m2, vi = s$sd1^2 / s$n1 + s$sd2^2 / s$n2)
  } else list(yi = s$y, vi = s$se^2)
}

# metafor EE pool. Returns list(est, reason).
pool_ee <- function(yi, vi) {
  r <- tryCatch(suppressWarnings(rma(yi = yi, vi = vi, method = "EE")), error = function(e) e)
  if (inherits(r, "error")) return(list(est = NA_real_, reason = conditionMessage(r)))
  est <- as.numeric(coef(r))
  if (!is.finite(est)) return(list(est = NA_real_, reason = "non-finite estimate"))
  list(est = est, reason = "")
}

closed_pool <- function(yi, vi) {
  ok <- is.finite(yi) & is.finite(vi) & vi > 0
  if (!any(ok)) return(NA_real_)
  w <- 1 / vi[ok]; sum(w * yi[ok]) / sum(w)
}

relerr <- function(a, r) abs(a - r) / pmax(1, abs(r))
