# Independent recomputation of the pipeline's quantities from the 57 rows (no metafor calls).
# oracle(y, s, di, sources, extra) -> named numeric vector. Formulas follow metafor's documented conventions.

reml_tau2 <- function(y, v, tol = 1e-13, maxit = 1000) {
  # Fisher scoring for REML, started at the DerSimonian-Laird-free value 0.1 like nothing in the pipeline (independent start)
  tau2 <- max(0, var(y) - mean(v))
  for (i in seq_len(maxit)) {
    w <- 1 / (v + tau2); mu <- sum(w * y) / sum(w)
    P <- diag(w) - tcrossprod(w) / sum(w)
    r <- y - mu
    score <- -0.5 * sum(diag(P)) + 0.5 * sum((P %*% y)^2)
    info  <- 0.5 * sum(P * P)
    new <- max(0, tau2 + score / info)
    if (abs(new - tau2) < tol) { tau2 <- new; break }
    tau2 <- new
  }
  tau2
}

wls <- function(y, v, x) {           # weighted least squares with weights 1/v; returns coef, unscaled cov, rss
  X <- cbind(1, x); W <- 1 / v
  XtWX <- crossprod(X, W * X); b <- solve(XtWX, crossprod(X, W * y))
  res <- y - X %*% b
  list(b = drop(b), V = solve(XtWX), rss = sum(W * res^2))
}

trimfill_L0 <- function(y, v) {
  k <- length(y)
  # side: metafor regresses y on sqrt(v) with the model's method (REML here) and uses the slope sign
  sl <- {
    X <- cbind(1, sqrt(v))
    # REML meta-regression tau2 by Fisher scoring
    tau2 <- 0
    for (i in 1:1000) {
      w <- 1 / (v + tau2); W <- diag(w)
      P <- W - W %*% X %*% solve(t(X) %*% W %*% X) %*% t(X) %*% W
      score <- -0.5 * sum(diag(P)) + 0.5 * sum((P %*% y)^2)
      info <- 0.5 * sum(P * P)
      new <- max(0, tau2 + score / info)
      if (abs(new - tau2) < 1e-13) { tau2 <- new; break }
      tau2 <- new
    }
    w <- 1 / (v + tau2)
    drop(solve(crossprod(X, w * X), crossprod(X, w * y)))[2]
  }
  side <- if (sl > 0) "left" else "right"
  yy <- if (side == "right") -y else y
  o <- order(yy); yy <- yy[o]; vv <- v[o]
  k0 <- 0
  for (it in 1:100) {
    keep <- seq_len(k - k0)
    t2 <- reml_tau2(yy[keep], vv[keep]); w <- 1 / (vv[keep] + t2); b <- sum(w * yy[keep]) / sum(w)
    yc <- yy - b
    rk <- rank(abs(yc))
    Sr <- sum(rk[yc > 0])
    k0new <- max(0, round((4 * Sr - k * (k + 1)) / (2 * k - 1)))
    if (k0new == k0) break
    k0 <- k0new
  }
  if (k0 > 0) {
    idx <- (k - k0 + 1):k
    yf <- c(yy, 2 * b - yy[idx]); vf <- c(vv, vv[idx])
  } else { yf <- yy; vf <- vv }
  t2 <- reml_tau2(yf, vf); w <- 1 / (vf + t2); mu <- sum(w * yf) / sum(w); se <- sqrt(1 / sum(w))
  if (side == "right") mu <- -mu
  c(taf_k0 = k0, taf_est = mu, taf_se = se, taf_tau2 = t2, taf_side_left = as.numeric(side == "left"))
}

gibbs <- function(y, v) {               # the pipeline's sampler re-implemented line by line (same RNG call order)
  set.seed(42); n_iter <- 10000; n_burn <- 2000; k <- length(y)
  mu <- 0; tau2 <- 0.1; ms <- numeric(n_iter); ts <- numeric(n_iter)
  for (i in 1:n_iter) {
    w <- 1 / (v + tau2); mv <- 1 / (sum(w) + 1 / 0.25); mm <- mv * (sum(w * y) + 0)
    mu <- rnorm(1, mm, sqrt(mv))
    tau2 <- 1 / rgamma(1, 2 + k / 2, 0.1 + sum((y - mu)^2 / (2 * v)))
    ms[i] <- mu; ts[i] <- tau2
  }
  mp <- ms[(n_burn + 1):n_iter]; tp <- ts[(n_burn + 1):n_iter]
  q <- quantile(mp, c(.025, .975), names = FALSE)
  c(gibbs_mean = mean(mp), gibbs_sd = sd(mp), gibbs_q025 = q[1], gibbs_q975 = q[2],
    gibbs_tau_mean = mean(sqrt(tp)), gibbs_p_under = mean(mp < 0))
}

oracle <- function(y, s, di, conc, pooled_rct, pooled_obs) {
  v <- s^2; k <- length(y); out <- c(k = k)
  # standard RE (REML), Wald
  t2 <- reml_tau2(y, v); w <- 1 / (v + t2); mu <- sum(w * y) / sum(w); se <- sqrt(1 / sum(w))
  wf <- 1 / v; muf <- sum(wf * y) / sum(wf)
  QE <- sum(wf * (y - muf)^2); s2 <- (k - 1) * sum(wf) / (sum(wf)^2 - sum(wf^2))
  z <- mu / se
  out <- c(out, re_est = mu, re_se = se, re_tau2 = t2, re_z = z, re_p = 2 * pnorm(-abs(z)),
           re_cilb = mu - qnorm(.975) * se, re_ciub = mu + qnorm(.975) * se,
           re_I2 = 100 * t2 / (t2 + s2), re_H2 = (t2 + s2) / s2, re_QE = QE, re_QEp = pchisq(QE, k - 1, lower.tail = FALSE),
           pi_lb = mu - qnorm(.975) * sqrt(t2 + se^2), pi_ub = mu + qnorm(.975) * sqrt(t2 + se^2))
  # Hartung-Knapp (metafor test = "knha", no truncation)
  qhk <- sum(w * (y - mu)^2) / (k - 1); sehk <- sqrt(qhk / sum(w)); tc <- qt(.975, k - 1)
  out <- c(out, hk_se = sehk, hk_cilb = mu - tc * sehk, hk_ciub = mu + tc * sehk, hk_p = 2 * pt(-abs(mu / sehk), k - 1))
  # PET / PEESE as rma(method = "FE") with a moderator: WLS, model-based SE, z tests
  for (nm in c("pet", "peese")) {
    f <- wls(y, v, if (nm == "pet") s else v); se2 <- sqrt(diag(f$V)); zz <- f$b / se2
    out <- c(out, setNames(c(unname(f$b), unname(se2), 2 * pnorm(-abs(zz)), f$b[1] - qnorm(.975) * se2[1], f$b[1] + qnorm(.975) * se2[1]),
                           paste0(nm, c("_b0", "_b1", "_se0", "_se1", "_p0", "_p1", "_cilb", "_ciub"))))
  }
  # "limit meta-analysis" as coded: lm(y ~ s, weights = 1/v): WLS with residual dispersion, t on k-2 df
  f <- wls(y, v, s); sig2 <- f$rss / (k - 2); se2 <- sqrt(diag(f$V) * sig2); tq <- qt(.975, k - 2)
  b <- unname(f$b); se2 <- unname(se2)
  out <- c(out, lim_b0 = b[1], lim_b1 = b[2], lim_se0 = se2[1], lim_cilb = b[1] - tq * se2[1],
           lim_ciub = b[1] + tq * se2[1], lim_p0 = 2 * pt(-abs(b[1] / se2[1]), k - 2),
           lim_p1 = 2 * pt(-abs(b[2] / se2[2]), k - 2))
  # conjugate "Bayesian" row (fixed-effect likelihood x N(0, 0.5^2) prior)
  pm <- sum(y / v) / sum(1 / v); ps <- sqrt(1 / sum(1 / v)); pp <- 1 / ps^2 + 1 / 0.25
  bm <- (pm / ps^2) / pp; bs <- sqrt(1 / pp)
  out <- c(out, conj_mean = bm, conj_sd = bs)
  # concordance / discordance index
  for (th in c(1.5, 2, 2.5, 3)) out[paste0("n_conc_", th)] <- sum(di < th)
  out["di_formula_maxdiff"] <- max(abs(di - abs(y) / s))
  out["n_conc_flag"] <- sum(conc)
  out["n_p_025_05"] <- { p <- 2 * pnorm(-abs(y / s)); sum(p >= 0.025 & p < 0.05) }
  # subgroup REML fits
  for (g in c(TRUE, FALSE)) {
    yy <- y[conc == g]; vv <- v[conc == g]; tt <- reml_tau2(yy, vv); ww <- 1 / (vv + tt)
    m <- sum(ww * yy) / sum(ww); sg <- sqrt(1 / sum(ww)); wf <- 1 / vv
    s2g <- (length(yy) - 1) * sum(wf) / (sum(wf)^2 - sum(wf^2))
    nm <- if (g) "conc" else "disc"
    out <- c(out, setNames(c(m, m - qnorm(.975) * sg, m + qnorm(.975) * sg, 100 * tt / (tt + s2g), tt),
                           paste0(nm, c("_est", "_cilb", "_ciub", "_I2", "_tau2"))))
  }
  c(out, trimfill_L0(y, v), gibbs(y, v))
}
