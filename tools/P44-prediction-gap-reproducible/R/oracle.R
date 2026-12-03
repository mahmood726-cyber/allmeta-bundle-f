# R reference for every Pairwise70 file: extraction (kind), metafor DL and REML fits, every interval variant of
# PREREG section 5, and the app-independent self-checks S1-S5 (PREREG section 4, A1).
fit_reml <- function(y, v, test) {
  ctl <- list(threshold = 1e-10, maxiter = 1000)
  m <- tryCatch(rma(y, v, method = "REML", test = test, control = ctl), error = function(e) NULL)
  if (is.null(m)) m <- tryCatch(rma(y, v, method = "REML", test = test, control = c(ctl, stepadj = 0.5)), error = function(e) NULL)
  m
}

oracle_corpus <- function(corpus) {
  files <- sort(list.files(corpus, "[.]rda$", full.names = TRUE))
  SC <- new.env(); SC$cat <- SC$rev <- SC$item <- character(); SC$a <- SC$r <- numeric(); SC$pass <- logical()
  addself <- function(cat, id, item, a, r, pass = close_rel(a, r)) {
    SC$cat <- c(SC$cat, cat); SC$rev <- c(SC$rev, id); SC$item <- c(SC$item, item)
    SC$a <- c(SC$a, as.numeric(a)); SC$r <- c(SC$r, as.numeric(r)); SC$pass <- c(SC$pass, isTRUE(pass)) }
  rows <- lapply(files, function(p) {
    id <- basename(p); rv <- extract_review(p)
    out <- list(file = id, kind = rv$kind, reason = rv$reason, review_id = rv$review_id, n_valid = rv$n_valid)
    if (rv$kind != "eligible") return(out)
    y <- rv$yi; v <- rv$sei^2; k <- rv$k
    out <- c(out, list(k = k, scale = rv$scale, yi = y, sei = rv$sei, analysis_name = rv$analysis_name))
    ## DL: metafor is the reference; closed form is self-check S1
    md <- suppressWarnings(rma(y, v, method = "DL"))
    cf <- dl(y, v)
    DL <- list(mu = as.numeric(md$beta), se = md$se, tau2 = md$tau2, Q = md$QE, I2 = md$I2, p = md$pval,
               ci = c(md$ci.lb, md$ci.ub))
    for (nm in c("mu", "se", "tau2", "Q", "I2")) addself("S1_dl_closed_form", id, nm, cf[[nm]], DL[[nm]])
    DL$pi_k2 <- pi_t(DL$mu, DL$se, DL$tau2, k - 2); DL$pi_k1 <- pi_t(DL$mu, DL$se, DL$tau2, k - 1)
    DL$hksj <- hksj_ci(y, v, DL$mu, DL$tau2)
    out$DL <- DL
    ## REML
    mz <- suppressWarnings(fit_reml(y, v, "z")); mt <- suppressWarnings(fit_reml(y, v, "t"))
    if (is.null(mz) || is.null(mt)) { out$reml_ok <- FALSE; return(out) }
    out$reml_ok <- TRUE
    RE <- list(mu = as.numeric(mz$beta), se = mz$se, tau2 = mz$tau2, Q = mz$QE, I2 = mz$I2, ci = c(mz$ci.lb, mz$ci.ub))
    RE$pi_k1 <- pi_t(RE$mu, RE$se, RE$tau2, k - 1); RE$pi_k2 <- pi_t(RE$mu, RE$se, RE$tau2, k - 2)
    RE$hksj <- hksj_ci(y, v, RE$mu, RE$tau2)
    out$REML <- RE
    pt <- predict(mt); pz <- predict(mz)
    addself("S2_reml_pi_vs_metafor_test_t", id, "pi.lb", RE$pi_k1[1], pt$pi.lb)
    addself("S2_reml_pi_vs_metafor_test_t", id, "pi.ub", RE$pi_k1[2], pt$pi.ub)
    ind <- reml_indep(y, v)
    addself("S3_reml_tau2_independent", id, "tau2", ind$tau2, RE$tau2, pass = abs(ind$tau2 - RE$tau2) <= 1e-6 * max(1, abs(RE$tau2)))
    pi_ind <- pi_t(ind$mu, ind$se, ind$tau2, k - 1)
    c_ind <- cls(ci_z(ind$mu, ind$se), pi_ind); c_ref <- cls(RE$ci, RE$pi_k1)
    tie_i <- any(abs(c(RE$ci, RE$pi_k1, ci_z(ind$mu, ind$se), pi_ind)) < 1e-6)   # bound this close to 0: class may flip
    addself("S3_reml_class_independent", id, "class", as.numeric(c_ind == c_ref), 1, pass = c_ind == c_ref || tie_i)
    for (lab in c("DL", "REML")) {
      F <- out[[lab]]
      if (F$tau2 == 0) addself("S4_tau2zero_pi_wider_than_zci", id, lab, diff(F$pi_k1), diff(F$ci), pass = diff(F$pi_k1) > diff(F$ci))
    }
    ma <- suppressWarnings(tryCatch(rma(y, v, method = "REML", test = "adhoc", control = list(threshold = 1e-10, maxiter = 1000)), error = function(e) NULL))
    if (!is.null(ma) && abs(ma$tau2 - RE$tau2) < 1e-12) {
      addself("S5_hksj_floor_vs_metafor_adhoc", id, "ci.lb", RE$hksj[1], ma$ci.lb)
      addself("S5_hksj_floor_vs_metafor_adhoc", id, "ci.ub", RE$hksj[2], ma$ci.ub)
    }
    out$default_z_pi_equals_ci <- isTRUE(all.equal(c(pz$pi.lb, pz$pi.ub), c(pz$ci.lb, pz$ci.ub), tolerance = 0))
    out
  })
  names(rows) <- vapply(rows, `[[`, "", "file")
  list(rows = rows, self = data.frame(category = SC$cat, review = SC$rev, item = SC$item, app = SC$a, ref = SC$r,
                                      pass = SC$pass, stringsAsFactors = FALSE))
}
