# Scoring: one row per scalar check (category, review, item, app, ref, pass, tie).
ck <- function() { e <- new.env(); e$cat <- e$rev <- e$item <- character(); e$a <- e$r <- numeric()
  e$pass <- e$tie <- logical(); e }
add <- function(e, cat, rev, item, a, r, pass = NULL, tie = FALSE) {
  a <- if (is.null(a) || length(a) == 0) NA_real_ else suppressWarnings(jnum(a))
  r <- if (is.null(r) || length(r) == 0) NA_real_ else suppressWarnings(as.numeric(r))
  if (is.null(pass)) pass <- close_rel(a, r)
  e$cat <- c(e$cat, cat); e$rev <- c(e$rev, rev); e$item <- c(e$item, item); e$a <- c(e$a, a); e$r <- c(e$r, r)
  e$pass <- c(e$pass, isTRUE(pass)); e$tie <- c(e$tie, isTRUE(tie)) }
as_df <- function(e) data.frame(category = e$cat, review = e$rev, item = e$item, app = e$a, ref = e$r,
                                pass = e$pass, tie = e$tie, stringsAsFactors = FALSE)
CLS <- c("FALSE_REASSURANCE", "CONCORDANT_SIG", "CONCORDANT_NS", "HIDDEN_SIGNAL")

## reference row values for one review under a PI df rule ("k2" = app's declared t_(k-2), "k1" = Handbook t_(k-1))
ref_vals <- function(o, rule) {
  D <- o$DL; pi <- if (rule == "k2") D$pi_k2 else D$pi_k1
  list(theta = D$mu, se = D$se, tau2 = D$tau2, I2 = D$I2, ci_lo = D$ci[1], ci_hi = D$ci[2], pi_lo = pi[1], pi_hi = pi[2],
       pi_ci_ratio = diff(pi) / diff(D$ci), p_value = D$p, cls = cls(D$ci, pi), tie = near0(D$ci, pi))
}

## G1 / G2 per review: capture (app) vs oracle
compare_capture <- function(cap, ref, rule, cat = "G1") {
  e <- ck(); rows <- setNames(cap$rows, vapply(cap$rows, `[[`, "", "file"))
  for (f in names(ref$rows)) {
    o <- ref$rows[[f]]; a <- rows[[f]]
    akind <- if (is.null(a)) "absent" else a$kind
    add(e, paste0(cat, "_kind"), f, "kind", NA, NA, pass = identical(akind, o$kind))
    if (o$kind != "eligible" || akind != "eligible") next
    add(e, paste0(cat, "_extract"), f, "k", a$k, o$k, pass = identical(as.integer(a$k), as.integer(o$k)))
    add(e, paste0(cat, "_extract"), f, "scale", NA, NA, pass = identical(a$scale, o$scale))
    if (!identical(as.integer(a$k), as.integer(o$k))) next
    for (j in seq_len(o$k)) { add(e, paste0(cat, "_extract"), f, paste0("yi#", j), a$yi[[j]], o$yi[j])
                              add(e, paste0(cat, "_extract"), f, paste0("sei#", j), a$sei[[j]], o$sei[j]) }
    R <- ref_vals(o, rule)
    for (nm in c("theta", "se", "tau2", "I2", "ci_lo", "ci_hi", "p_value")) add(e, paste0(cat, "_fit"), f, nm, a[[nm]], R[[nm]])
    for (nm in c("pi_lo", "pi_hi", "pi_ci_ratio")) add(e, paste0(cat, "_pi"), f, nm, a[[nm]], R[[nm]])
    add(e, paste0(cat, "_class"), f, "class", match(a$cls, CLS), match(R$cls, CLS), pass = identical(a$cls, R$cls), tie = R$tie)
  }
  for (f in setdiff(names(rows), names(ref$rows))) add(e, paste0(cat, "_kind"), f, "extra file in capture", NA, NA, pass = FALSE)
  as_df(e)
}

## the app's run_pipeline() summary, recomputed from oracle values with the app's rounding (pipeline.py)
pyround <- function(x, d) {   # Python round(): correctly rounded decimal, ties to even
  vapply(x, function(v) as.numeric(sprintf(paste0("%.", d, "f"), v)), 0)
}
oracle_summary <- function(ref, rule) {
  E <- Filter(function(o) o$kind == "eligible", ref$rows)
  R <- lapply(E, ref_vals, rule = rule)
  cl <- vapply(R, `[[`, "", "cls"); n <- length(R)
  ratio <- pyround(vapply(R, `[[`, 0, "pi_ci_ratio"), 2); i2 <- pyround(vapply(R, `[[`, 0, "I2"), 1)
  rr <- ratio[ratio < 100]; nsig <- sum(cl %in% CLS[1:2]); nf <- sum(cl == CLS[1])
  c(n_reviews = n, FALSE_REASSURANCE = nf, CONCORDANT_SIG = sum(cl == CLS[2]), CONCORDANT_NS = sum(cl == CLS[3]),
    HIDDEN_SIGNAL = sum(cl == CLS[4]), n_significant = nsig, n_false_reassurance = nf,
    pct_false_reassurance = pyround(if (nsig > 0) nf / nsig * 100 else 0, 1),
    ratio_mean = pyround(mean(rr), 2), ratio_median = pyround(median(rr), 2),
    ratio_q25 = pyround(quantile(rr, 0.25, type = 7, names = FALSE), 2), ratio_q75 = pyround(quantile(rr, 0.75, type = 7, names = FALSE), 2),
    I2_mean = pyround(mean(i2), 1), I2_pct_above_50 = pyround(sum(i2 > 50) / n * 100, 1), I2_pct_above_75 = pyround(sum(i2 > 75) / n * 100, 1))
}
summary_vec <- function(s) c(n_reviews = s$n_reviews, unlist(s$classification_counts[CLS]), n_significant = s$n_significant,
  n_false_reassurance = s$n_false_reassurance, pct_false_reassurance = s$pct_false_reassurance,
  ratio_mean = s$pi_ci_ratio$mean, ratio_median = s$pi_ci_ratio$median, ratio_q25 = s$pi_ci_ratio$q25, ratio_q75 = s$pi_ci_ratio$q75,
  I2_mean = s$I2_distribution$mean, I2_pct_above_50 = s$I2_distribution$pct_above_50, I2_pct_above_75 = s$I2_distribution$pct_above_75)
compare_summary <- function(app_summary, ref, rule, cat, corpus) {
  e <- ck(); a <- summary_vec(app_summary); r <- oracle_summary(ref, rule)
  for (nm in names(r)) add(e, cat, corpus, nm, a[[nm]], r[[nm]])
  as_df(e)
}

## G3: a results CSV (4 dp) vs another CSV or vs the oracle; class exact; tolerance 5e-5 absolute
CSVNUM <- c("theta", "ci_lo", "ci_hi", "pi_lo", "pi_hi", "tau2")
compare_csv <- function(csv, ref_list, cat, corpus, label) {
  # ref_list: oracle row values (theta, ci_lo, ..., cls, tie, k, review_id) in app output order (sorted files)
  e <- ck()
  add(e, cat, corpus, paste(label, "row count"), nrow(csv), length(ref_list), pass = nrow(csv) == length(ref_list))
  for (i in seq_len(min(nrow(csv), length(ref_list)))) {
    rid <- csv$review_id[i]; o <- ref_list[[i]]
    if (!identical(as.character(rid), o$review_id)) { add(e, cat, rid, paste(label, "row matched"), NA, NA, pass = FALSE); next }
    add(e, cat, rid, paste(label, "k"), csv$k[i], o$k, pass = csv$k[i] == o$k)
    for (nm in CSVNUM) add(e, cat, rid, paste(label, nm), csv[[nm]][i], o[[nm]], pass = abs(csv[[nm]][i] - o[[nm]]) <= 5e-5 + 1e-12)
    add(e, cat, rid, paste(label, "class"), NA, NA, pass = identical(csv$discordance[i], o$cls), tie = isTRUE(o$tie))
  }
  as_df(e)
}
ref_list <- function(ref, rule) lapply(Filter(function(o) o$kind == "eligible", ref$rows),
  function(o) c(ref_vals(o, rule), list(k = o$k, review_id = o$review_id)))
