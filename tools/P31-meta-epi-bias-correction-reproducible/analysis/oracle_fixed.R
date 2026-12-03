# Oracle pieces for the FIXED pipeline (commit 0ca6f4f): corrected Gibbs, corrected power, step-function selection model.

gibbs_fixed <- function(y, v) {          # data augmentation, same RNG call order as the fixed script
  set.seed(42); n_iter <- 10000; n_burn <- 2000; k <- length(y)
  mu <- 0; tau2 <- 0.1; theta <- y; ms <- numeric(n_iter); ts <- numeric(n_iter)
  for (i in 1:n_iter) {
    tv <- 1 / (1 / v + 1 / tau2); theta <- rnorm(k, tv * (y / v + mu / tau2), sqrt(tv))
    mv <- 1 / (k / tau2 + 1 / 0.25); mu <- rnorm(1, mv * (sum(theta) / tau2), sqrt(mv))
    tau2 <- 1 / rgamma(1, 2 + k / 2, 0.1 + sum((theta - mu)^2) / 2)
    ms[i] <- mu; ts[i] <- tau2
  }
  mp <- ms[(n_burn + 1):n_iter]; tp <- ts[(n_burn + 1):n_iter]
  q <- quantile(mp, c(.025, .975), names = FALSE)
  c(gibbs_mean = mean(mp), gibbs_sd = sd(mp), gibbs_q025 = q[1], gibbs_q975 = q[2],
    gibbs_tau_mean = mean(sqrt(tp)), gibbs_p_under = mean(mp < 0))
}

# posterior means by 2-D quadrature under the same priors (statistical check of the sampler, not exact)
quad_posterior <- function(y, v) {
  mu_g <- seq(-0.6, 0.6, length.out = 601); t2_g <- seq(1e-4, 1.2, length.out = 1200)
  lp <- sapply(t2_g, function(t2) { sv <- sqrt(v + t2)
    colSums(dnorm(outer(y, mu_g, "-") / sv, log = TRUE) - log(sv)) + dnorm(mu_g, 0, 0.5, log = TRUE) - 3 * log(t2) - 0.1 / t2 })
  w <- exp(lp - max(lp)); w <- w / sum(w)
  c(quad_mu = sum(rowSums(w) * mu_g), quad_tau = sum(colSums(w) * sqrt(t2_g)))
}

power_fixed <- function(s, tau2 = 0.1258, n = 57) {
  se_p <- sqrt((mean(s)^2 + tau2) / n); r <- c(0.80, 0.85, 0.90, 0.95, 1.05, 1.10, 1.15, 1.20)
  setNames(round(100 * (pnorm(log(r) / se_p - qnorm(.975)) + pnorm(-log(r) / se_p - qnorm(.975))), 1), paste0("power_", r))
}

# Vevea-Hedges step-function selection model, one-sided p = 1 - Phi(y / sqrt(v)) (metafor's default alternative = "greater")
selmodel_step <- function(y, v, steps) {
  if (tail(steps, 1) < 1) steps <- c(steps, 1)
  cuts <- c(0, steps); J <- length(steps); p <- pnorm(y / sqrt(v), lower.tail = FALSE)
  grp <- findInterval(p, cuts, left.open = TRUE, rightmost.closed = TRUE); grp[grp == 0] <- 1
  nll <- function(par) {
    mu <- par[1]; tau2 <- exp(par[2]); delta <- c(1, exp(par[-(1:2)])); sd_ <- sqrt(v + tau2)
    # probability that a study's p falls in interval j: y between sqrt(v)*qnorm(1-b) and sqrt(v)*qnorm(1-a)
    A <- sapply(seq_len(J), function(j) pnorm((sqrt(v) * qnorm(1 - cuts[j]) - mu) / sd_) -
                                        pnorm((sqrt(v) * qnorm(1 - cuts[j + 1]) - mu) / sd_))
    -sum(log(delta[grp]) + dnorm(y, mu, sd_, log = TRUE) - log(drop(A %*% delta)))
  }
  t0 <- reml_tau2(y, v)
  fit <- optim(c(0, log(max(t0, 1e-4)), rep(0, J - 1)), nll, method = "BFGS",
               control = list(reltol = 1e-14, maxit = 10000))
  fit <- optim(fit$par, nll, method = "Nelder-Mead", control = list(reltol = 1e-15, maxit = 20000))
  fit <- optim(fit$par, nll, method = "BFGS", control = list(reltol = 1e-15, maxit = 10000))
  c(est = fit$par[1], tau2 = exp(fit$par[2]), setNames(exp(fit$par[-(1:2)]), paste0("delta", 1 + seq_len(J - 1))), nll = fit$value)
}
