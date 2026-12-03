# Pre-registered headline proportions (PREREG section 5), item kinds (section 2) and I2 bands, from the oracle only.
VARIANTS <- list(   # name = c(estimator, significance CI, PI)
  H_primary = c("REML", "ci", "pi_k1"), H_repo = c("DL", "ci", "pi_k2"), S_DL_k1 = c("DL", "ci", "pi_k1"),
  S_REML_k2 = c("REML", "ci", "pi_k2"), S_HKSJ = c("REML", "hksj", "pi_k1"))

kinds_table <- function(ref, corpus) {
  R <- ref$rows; kind <- vapply(R, `[[`, "", "kind"); reason <- vapply(R, function(o) if (is.null(o$reason)) "" else o$reason, "")
  E <- Filter(function(o) o$kind == "eligible", R); rid <- vapply(E, `[[`, "", "review_id")
  dup <- rid[duplicated(rid)]
  fid <- vapply(R, function(o) if (is.null(o$review_id)) "" else o$review_id, "")
  nv <- vapply(R, function(o) as.integer(o$n_valid), 0L)
  data.frame(corpus = corpus, item = c("files", "eligible (k>=3)", "no_primary: no analysis rows", "no_primary: primary analysis < 3 rows",
                                       "no_primary: < 3 valid studies", "  of which exactly 2 valid studies (PI defined under t_(k-1), excluded by app)",
                                       "load_error", "duplicate review_id among eligible (extra copies)", "duplicate review_id among all files (extra copies)", "REML non-estimable",
                                       "tau2 = 0 (DL)", "tau2 = 0 (REML)", "default z-based predict() PI identical to CI (REML)"),
             n = c(length(R), length(E), sum(reason == "no_analysis"), sum(reason == "primary_rows_lt3"),
                   sum(reason == "valid_studies_lt3"), sum(reason == "valid_studies_lt3" & nv == 2), sum(kind == "load_error"),
                   length(dup), sum(duplicated(fid[nzchar(fid)])), sum(!vapply(E, function(o) isTRUE(o$reml_ok), TRUE)),
                   sum(vapply(E, function(o) o$DL$tau2 == 0, TRUE)),
                   sum(vapply(E, function(o) isTRUE(o$reml_ok) && o$REML$tau2 == 0, TRUE)),
                   sum(vapply(E, function(o) isTRUE(o$default_z_pi_equals_ci), TRUE))), stringsAsFactors = FALSE)
}

dedup <- function(E, unsuffixed = 0L) {   # keep the highest pubN per review_id; a file without _pubN_ counts as pub `unsuffixed` (A2)
  nm <- names(E); pub <- ifelse(grepl("_pub[0-9]+_", nm), suppressWarnings(as.integer(sub(".*_pub([0-9]+)_.*", "\\1", nm))), unsuffixed)
  rid <- vapply(E, `[[`, "", "review_id")
  o <- order(rid, -pub); keep <- o[!duplicated(rid[o])]; E[sort(keep)]
}

classify_variant <- function(E, v, dl_fallback = FALSE) {
  lapply(E, function(o) {
    F <- if (v[1] == "REML" && !isTRUE(o$reml_ok)) { if (dl_fallback) o$DL else return(NULL) } else o[[v[1]]]
    ci <- F[[v[2]]]; pi <- F[[v[3]]]
    list(review_id = o$review_id, sig = excl0(ci), fr = excl0(ci) && !excl0(pi), cls = cls(ci, pi), tie = near0(ci, pi))
  })
}

headline_rows <- function(ref, corpus) {
  E <- Filter(function(o) o$kind == "eligible", ref$rows); out <- list()
  one <- function(name, rows, note) {
    rows <- Filter(Negate(is.null), rows); sig <- vapply(rows, `[[`, TRUE, "sig"); fr <- vapply(rows, `[[`, TRUE, "fr")
    ties <- sum(vapply(rows, `[[`, TRUE, "tie")); w <- wilson(sum(fr), sum(sig))
    data.frame(corpus = corpus, variant = name, n_reviews = length(rows), n_significant = sum(sig), n_false_reassurance = sum(fr),
               pct = round(100 * sum(fr) / sum(sig), 2), wilson_lo = round(100 * w[1], 2), wilson_hi = round(100 * w[2], 2),
               near_null_ties = ties, note = note, stringsAsFactors = FALSE)
  }
  nre <- sum(!vapply(E, function(o) isTRUE(o$reml_ok), TRUE))
  for (nm in names(VARIANTS)) {
    v <- VARIANTS[[nm]]
    out[[length(out) + 1]] <- one(nm, classify_variant(E, v), if (v[1] == "REML") sprintf("REML non-estimable excluded: %d", nre) else "")
    if (v[1] == "REML" && nre > 0) out[[length(out) + 1]] <- one(paste0(nm, "_DLsub"), classify_variant(E, v, TRUE), "DL substituted where REML non-estimable")
  }
  Ed <- dedup(E)
  out[[length(out) + 1]] <- one("S_dedup", classify_variant(Ed, VARIANTS$H_primary), sprintf("%d duplicate copies removed", length(E) - length(Ed)))
  Ea <- dedup(E, 1e6L)   # A2 (post hoc): the alternative reading, keep the file without a pubN suffix
  out[[length(out) + 1]] <- one("S_dedup_A2_keep_unsuffixed", classify_variant(Ea, VARIANTS$H_primary), sprintf("%d duplicate copies removed", length(E) - length(Ea)))
  do.call(rbind, out)
}

## figure-3 rule of generate_figures.py: significant = round(p, 6) < 0.05; band on round(I2, 1); Q-based I2 for every variant
i2_bands <- function(ref, corpus) {
  E <- Filter(function(o) o$kind == "eligible", ref$rows); out <- list()
  bands <- list(c(0, 25), c(25, 50), c(50, 75), c(75, 100))
  for (nm in c("H_primary", "H_repo")) {
    v <- VARIANTS[[nm]]
    rr <- lapply(E, function(o) { if (v[1] == "REML" && !isTRUE(o$reml_ok)) return(NULL); F <- o[[v[1]]]
      p <- 2 * pnorm(-abs(F$mu / F$se)); list(sig = pyround(p, 6) < 0.05, i2 = pyround(o$DL$I2, 1),
                                              fr = excl0(F$ci) && !excl0(F[[v[3]]])) })
    rr <- Filter(Negate(is.null), rr)
    for (b in bands) {
      s <- Filter(function(x) x$sig && x$i2 >= b[1] && x$i2 < b[2], rr); nf <- sum(vapply(s, `[[`, TRUE, "fr"))
      out[[length(out) + 1]] <- data.frame(corpus = corpus, variant = nm, band = sprintf("[%g,%g)", b[1], b[2]), n_significant = length(s),
                                           n_false_reassurance = nf, pct = if (length(s)) round(100 * nf / length(s), 2) else NA)
    }
  }
  do.call(rbind, out)
}

per_review <- function(ref, corpus) {
  E <- Filter(function(o) o$kind == "eligible", ref$rows)
  do.call(rbind, lapply(names(E), function(f) { o <- E[[f]]
    cv <- function(v) { F <- if (v[1] == "REML" && !isTRUE(o$reml_ok)) NULL else o[[v[1]]]; if (is.null(F)) NA else cls(F[[v[2]]], F[[v[3]]]) }
    data.frame(corpus = corpus, file = f, review_id = o$review_id, k = o$k, scale = o$scale,
               tau2_DL = signif(o$DL$tau2, 8), tau2_REML = if (isTRUE(o$reml_ok)) signif(o$REML$tau2, 8) else NA, I2_Q = round(o$DL$I2, 3),
               class_H_primary = cv(VARIANTS$H_primary), class_H_repo = cv(VARIANTS$H_repo), class_S_DL_k1 = cv(VARIANTS$S_DL_k1),
               class_S_REML_k2 = cv(VARIANTS$S_REML_k2), class_S_HKSJ = cv(VARIANTS$S_HKSJ), stringsAsFactors = FALSE) }))
}
