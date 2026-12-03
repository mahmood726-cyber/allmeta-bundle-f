# R oracle (PREREG s1): metafor 5.2.1 per specification, closed-form naive pool, uniroot t-mixture quantiles.
# Writes refs/oracle.json and results/oracle_selfchecks.csv.  Run from the archive root.
source("R/common.R")
suppressPackageStartupMessages(library(metafor))
OUT <- Sys.getenv("P64_OUT", ".")   # validate.R regenerates into a temporary folder and compares
# Fisher scoring cannot always reach 1e-13 (rounding); the chain relaxes to at most 1e-10, and the REML self-check bounds the result.
CTLS <- lapply(c(1e-13, 1e-12, 1e-11, 1e-10), function(th) list(tol = 1e-15, threshold = th, maxiter = 10000))
chain <- function(f) { msg <- ""; for (ctl in CTLS) { r <- tryCatch(f(ctl), error = function(e) { msg <<- conditionMessage(e); NULL }); if (!is.null(r)) return(r) }
  stop("oracle fit failed at every threshold: ", msg) }
selfchecks <- list(); fallback_n <- 0
sc_add <- function(id, what, value, tol) selfchecks[[length(selfchecks) + 1]] <<-
  data.frame(id = id, check = what, value = value, tol = tol, pass = is.finite(value) && abs(value) <= tol)

fit <- function(y, v, est, test = "z") {
  r <- tryCatch(chain(function(ctl) rma(y, v, method = est, test = test, control = ctl)), error = function(e) NULL)
  if (!is.null(r)) return(r)
  if (est != "REML") stop("non-REML fit failed")
  fallback_n <<- fallback_n + 1
  rma(y, v, method = "REML", tau2 = reml_root(y, v), test = test)
}

check_tau2 <- function(id, y, v, est, t2) {
  w <- 1 / (v + t2); mu <- sum(w * y) / sum(w); k <- length(y)
  if (est == "PM") {
    Q <- sum(w * (y - mu)^2)
    sc_add(id, "PM estimating equation", if (t2 > 0) (Q - (k - 1)) / max(1, k - 1) else max(0, Q - (k - 1)), 1e-10)
  } else if (est == "REML") {
    if (t2 > 1e-10) {   # below this metafor's value is a numerical zero: use the boundary check
      rhs <- sum(w^2 * ((y - mu)^2 + 1 / sum(w) - v)) / sum(w^2)
      sc_add(id, "REML fixed-point identity", (rhs - t2) / max(1, t2), 1e-10)
    } else {
      w0 <- 1 / v; mu0 <- sum(w0 * y) / sum(w0)   # score at 0 must be <= 0
      sc_add(id, "REML boundary score<=0", max(0, (sum(w0^2 * (y - mu0)^2) + sum(w0^2) / sum(w0) - sum(w0)) / sum(w0)), 1e-10)
    }
  }
}

spec1 <- function(id, y, v, est, ci) {
  if (ci == "Wald") {
    f <- fit(y, v, est, "z")
  } else {
    f <- fit(y, v, est, "adhoc")
    f0 <- fit(y, v, est, "z"); w <- 1 / (v + f0$tau2); k <- length(y)
    q <- sum(w * (y - c(f0$beta))^2) / (k - 1)
    sc_add(id, "adhoc variance = max(1,q)/sum(w)", (f$se^2 - max(1, q) / sum(w)) / max(1, f$se^2), 1e-12)
  }
  check_tau2(id, y, v, est, f$tau2)
  list(theta = c(f$beta), v = f$se^2, lo = f$ci.lb, hi = f$ci.ub, k = length(y), tau2 = f$tau2)
}

# REML by root of the score on [0, upper] (used only where metafor's Fisher scoring fails)
reml_root <- function(y, v) {
  score <- function(t2) { w <- 1 / (v + t2); mu <- sum(w * y) / sum(w); sum(w^2 * (y - mu)^2) + sum(w^2) / sum(w) - sum(w) }
  up <- 10 * (var(y) + max(v)) + 1
  if (score(0) <= 0) return(0)
  uniroot(score, c(0, up), tol = 1e-14, maxiter = 10000)$root
}
beta_of <- function(y, v, est) {
  r <- tryCatch(chain(function(ctl) rma(y, v, method = est, control = ctl)), error = function(e) NULL)
  if (!is.null(r)) return(c(r$beta))
  if (est != "REML") stop("non-REML fit failed")
  t2 <- reml_root(y, v); w <- 1 / (v + t2); sum(w * y) / sum(w)
}
# metafor::trimfill.rma.uni, L0, written out in R with the fit replaced by beta_of(); used only where metafor errors,
# and compared with metafor wherever metafor works (self-check "fill_r equals metafor").
fill_r <- function(y0, v0, est, side) {
  s <- if (side == "right") -1 else 1
  ix <- sort(s * y0, index.return = TRUE)$ix; y <- (s * y0)[ix]; v <- v0[ix]; k <- length(y)
  k0 <- 0; sav <- -1; iter <- 0
  while (abs(k0 - sav) > 0 && k0 < k && iter < 100) {
    sav <- k0; iter <- iter + 1
    b <- beta_of(y[seq_len(k - k0)], v[seq_len(k - k0)], est)
    ct <- y - b; r <- rank(abs(ct), ties.method = "first"); rs <- sign(ct) * r
    k0 <- max(0, round((4 * sum(rs[rs > 0]) - k * (k + 1)) / (2 * k - 1)))
  }
  k0 <- min(k0, k - 1)
  if (k0 == 0) return(list(y = y0, v = v0, k0 = 0, side = side))
  ct <- y - b; add <- (-ct[(k - k0 + 1):k]) + b
  list(y = c(y0, s * add), v = c(v0, v[(k - k0 + 1):k]), k0 = k0, side = side)
}
# trim-and-fill: metafor (default side rule, estimator L0) -> filled data; fill_r only if metafor errors
fill <- function(y, v, est, id = "") {
  if (length(y) < 3) return(list(y = y, v = v, k0 = 0, side = NA))
  side <- { m <- chain(function(ctl) rma(y, v, mods = sqrt(v), method = est, control = ctl)); if (coef(m)[2] < 0) "right" else "left" }
  tf <- tryCatch(chain(function(ctl) trimfill(rma(y, v, method = est, control = ctl), side = side, estimator = "L0")), error = function(e) NULL)
  r <- fill_r(y, v, est, side)
  if (is.null(tf)) { fallback_n <<- fallback_n + 1; r$fallback <- TRUE; return(r) }
  out <- list(y = c(y, tf$yi[tf$fill]), v = c(v, tf$vi[tf$fill]), k0 = tf$k0, side = tf$side)
  sc_add(id, "fill_r equals metafor", if (length(out$y) != length(r$y)) Inf else max(abs(sort(out$y) - sort(r$y))), 1e-7)
  out
}

summaries <- function(id, specs) {
  th <- sapply(specs, `[[`, "theta"); V <- sapply(specs, `[[`, "v"); kk <- sapply(specs, `[[`, "k")
  sig <- sapply(specs, function(s) s$lo > 0 || s$hi < 0)
  nt <- sum(th / V) / sum(1 / V); nv <- 1 / sum(1 / V); z <- qnorm(0.975)
  naive <- list(theta = nt, lo = nt - z * sqrt(nv), hi = nt + z * sqrt(nv))
  sd <- sqrt(V); df <- pmax(1, kk - 1)
  Fm <- function(x) mean(pt((x - th) / sd, df))
  a <- min(th - 200 * sd); b <- max(th + 200 * sd)
  q <- function(p) uniroot(function(x) Fm(x) - p, c(a, b), tol = 1e-15, maxiter = 10000)$root
  lo <- q(0.025); hi <- q(0.975)
  sc_add(id, "mixture CDF at lower bound", Fm(lo) - 0.025, 1e-12)
  sc_add(id, "mixture CDF at upper bound", Fm(hi) - 0.975, 1e-12)
  wl <- list(theta = mean(th), lo = lo, hi = hi)
  naive$verdict <- if (naive$lo > 0 || naive$hi < 0) "robust" else "fragile"
  wl$verdict <- if (wl$lo > 0 || wl$hi < 0) "robust" else "fragile"
  list(n = length(specs), pct = 100 * mean(sig), naive = naive, wl = wl)
}

# ATLAS grid (page enumerate() and Python enumerate_specs())
atlas_grid <- function(id, yi, vi) {
  k <- length(yi); vars <- list(list("keep all", yi, vi))
  if (k > 3) {
    m <- sum(yi / vi) / sum(1 / vi); ord <- order(-abs(yi - m) / sqrt(vi))
    vars[[2]] <- list("drop 1 extreme", yi[-ord[1]], vi[-ord[1]])
    if (k > 4) vars[[3]] <- list("drop 2 extreme", yi[-ord[1:2]], vi[-ord[1:2]])
  }
  specs <- list(); fills <- list()
  for (o in vars) for (est in c("DL", "REML", "PM")) for (pb in c("raw", "tf")) {
    y <- o[[2]]; v <- o[[3]]
    if (pb == "tf") { if (length(y) < 3) next; f <- fill(y, v, est, id); y <- f$y; v <- f$v
      fills[[length(fills) + 1]] <- list(outlier = o[[1]], est = est, k0 = f$k0, side = f$side) }
    for (ci in c("Wald", "HKSJ")) {
      s <- spec1(id, y, v, est, ci); s$label <- paste(o[[1]], est, pb, ci, sep = "|"); specs[[length(specs) + 1]] <- s
    }
  }
  c(list(specs = specs, fills = fills), summaries(id, specs))
}

# ALLMETA grid (shared/spec-collapse.js buildSpecs())
allmeta_grid <- function(id, yi, vi) {
  se <- sqrt(vi); n <- length(yi)
  sub <- function(rule) {
    if (rule == "none" || n <= 3) return(seq_len(n))
    if (rule == "drop-imprecise") return(seq_len(n)[-which.max(se)])
    mu <- c(fit(yi, vi, "DL")$beta); seq_len(n)[-which.max(abs(yi - mu) / se)]
  }
  specs <- list(); fills <- list()
  for (est in c("DL", "PM", "REML")) for (ci in c("Wald", "HKSJ")) for (rule in c("none", "drop-resid", "drop-imprecise")) {
    ix <- sub(rule); y <- yi[ix]; v <- vi[ix]
    s <- spec1(id, y, v, est, ci); s$label <- paste(est, ci, rule, "raw", sep = "|"); specs[[length(specs) + 1]] <- s
    f <- fill(y, v, est, id)
    fills[[length(fills) + 1]] <- list(outlier = rule, est = est, ci = ci, k0 = f$k0, side = f$side)
    s <- spec1(id, f$y, f$v, est, ci); s$label <- paste(est, ci, rule, "tf", sep = "|"); specs[[length(specs) + 1]] <- s
  }
  c(list(specs = specs, fills = fills), summaries(id, specs))
}

corpus <- read_json_list("corpus/corpus.json")
mcb <- read_json_list("corpus/mc_b.json")
items <- lapply(corpus, function(d) list(id = d$id, yi = num(unlist(d$yi)), vi = num(unlist(d$vi))))
for (s in mcb) for (r in 1:20) items[[length(items) + 1]] <-
  list(id = sprintf("MCB%d_r%02d", s$scenario, r), yi = num(unlist(s$reps[[r]]$yi)), vi = num(unlist(s$reps[[r]]$vi)))
out <- lapply(items, function(d) list(id = d$id, atlas = atlas_grid(d$id, d$yi, d$vi), allmeta = allmeta_grid(d$id, d$yi, d$vi)))
names(out) <- sapply(items, `[[`, "id")
write_json_exact(out, file.path(OUT, "refs/oracle.json"))
scdf <- do.call(rbind, selfchecks)
dir.create(file.path(OUT, "results"), showWarnings = FALSE, recursive = TRUE)
write.csv(scdf, file.path(OUT, "results/oracle_selfchecks.csv"), row.names = FALSE)
cat(sprintf("oracle: %d items; self-checks %d/%d pass; metafor-failure fallbacks %d
", length(out), sum(scdf$pass), nrow(scdf), fallback_n))
