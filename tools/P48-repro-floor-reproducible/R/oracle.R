# P48 oracle: Rscript R/oracle.R <data_dir> <out_csv> <selfcheck_csv>
# Re-implements the atlas grid in R with metafor (PREREG section 3). No app code is used.
args <- commandArgs(TRUE)
here <- dirname(normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])))
source(file.path(here, "common.R"))
data_dir <- args[1]; out_csv <- args[2]; sc_csv <- args[3]
# PREREG A4 (post hoc): P48_UNIT=B makes one MA = one (Analysis.group, Analysis.number) pair (Cochrane comparison x
# analysis); unset or A keeps the pre-registered unit (one MA = one Analysis.number per file).
UNITB <- identical(Sys.getenv("P48_UNIT", "A"), "B")

SCEN <- c(A = "raw_extraction", B = "forest_plot_extraction")
MODES <- list(list(mode = "adaptive", dp = NA), list(mode = "fixed", dp = 1L), list(mode = "fixed", dp = 2L),
              list(mode = "fixed", dp = 3L))

inputs <- function(type, df) {
  if (type == "binary") list(ai = num(df$Experimental.cases), n1 = num(df$Experimental.N),
                             ci = num(df$Control.cases), n2 = num(df$Control.N))
  else if (type == "continuous") list(m1 = num(df$Experimental.mean), sd1 = num(df$Experimental.SD),
                                      n1 = num(df$Experimental.N), m2 = num(df$Control.mean),
                                      sd2 = num(df$Control.SD), n2 = num(df$Control.N))
  else list(y = num(df$GIV.Mean), se = num(df$GIV.SE))
}
round_inputs <- function(type, s, d) {
  if (type == "binary") lapply(s, r_app, d = 0)
  else if (type == "continuous") list(m1 = r_app(s$m1, d), sd1 = r_app(s$sd1, d), n1 = r_app(s$n1, 0),
                                      m2 = r_app(s$m2, d), sd2 = r_app(s$sd2, d), n2 = r_app(s$n2, 0))
  else list(y = r_app(s$y, d), se = r_app(s$se, d))
}

sc <- list(S1_n = 0, S1_fail = 0, S1_max = 0, S2_n = 0, S2_fail = 0, S2_max = 0, S3_n = 0, S3_fail = 0,
           roundR_n = 0, roundR_diff = 0, na_analysis_rows = 0)
chk2 <- function(type, s, yv) {
  cf <- yivi_closed(type, s)
  ok <- is.finite(yv$yi) & is.finite(yv$vi)
  if (!any(ok)) return(invisible())
  e <- pmax(relerr(yv$yi[ok], cf$yi[ok]), relerr(yv$vi[ok], cf$vi[ok]))
  e[!is.finite(e)] <- Inf
  sc$S2_n <<- sc$S2_n + sum(ok); sc$S2_fail <<- sc$S2_fail + sum(e > 1e-12); sc$S2_max <<- max(sc$S2_max, e)
}
chk1 <- function(p, yv) {
  cp <- closed_pool(yv$yi, yv$vi)
  if (is.na(p$est)) {
    # S3: metafor refused -> closed form must show a non-positive vi among finite-yi studies, or no valid study
    sc$S3_n <<- sc$S3_n + 1
    fin <- is.finite(yv$yi) & !is.na(yv$vi)
    consistent <- any(fin & yv$vi <= 0) || !any(fin & is.finite(yv$vi) & yv$vi > 0)
    sc$S3_fail <<- sc$S3_fail + (!consistent)
    return(invisible())
  }
  e <- relerr(p$est, cp); if (!is.finite(e)) e <- Inf
  sc$S1_n <<- sc$S1_n + 1; sc$S1_fail <<- sc$S1_fail + (e > 1e-12); sc$S1_max <<- max(sc$S1_max, e)
}
countR <- function(x, d) {
  x <- x[is.finite(x)]
  sc$roundR_n <<- sc$roundR_n + length(x); sc$roundR_diff <<- sc$roundR_diff + sum(round(x, d) != r_app(x, d))
}

files <- sort(list.files(data_dir, pattern = "[.]rda$", full.names = TRUE))
rows <- vector("list", 0); ri <- 0
for (f in files) {
  e <- new.env(); nm <- load(f, envir = e); df <- get(nm[1], e)
  rid <- sub("[.]rda$", "", basename(f))
  sc$na_analysis_rows <- sc$na_analysis_rows + sum(is.na(df$Analysis.number))
  df <- df[!is.na(df$Analysis.number), , drop = FALSE]
  if (UNITB) {
    if (is.null(df$Analysis.group) || any(is.na(df$Analysis.group))) stop(rid, ": missing Analysis.group")
    prs <- unique(df[, c("Analysis.group", "Analysis.number")]); prs <- prs[order(prs$Analysis.group, prs$Analysis.number), , drop = FALSE]
  } else { u <- sort(unique(df$Analysis.number)); prs <- data.frame(Analysis.group = rep(NA, length(u)), Analysis.number = u) }
  for (pi in seq_len(nrow(prs))) {
    gv <- prs$Analysis.group[pi]; an <- prs$Analysis.number[pi]
    sub <- if (UNITB) df[df$Analysis.group == gv & df$Analysis.number == an, , drop = FALSE] else
      df[df$Analysis.number == an, , drop = FALSE]
    type <- detect_type(sub); k <- nrow(sub)
    s0 <- inputs(type, sub)
    yv0 <- yivi_raw(type, s0); chk2(type, s0, yv0)
    p0 <- pool_ee(yv0$yi, yv0$vi); chk1(p0, yv0)
    for (scn in names(SCEN)) for (m in MODES) {
      d <- if (m$mode == "adaptive") adaptive_dp(type, scn) else m$dp
      if (scn == "A") {
        sr <- round_inputs(type, s0, d)
        if (type != "binary") for (nmv in names(s0)) countR(s0[[nmv]], if (nmv %in% c("n1", "n2")) 0 else d)
        yv <- yivi_raw(type, sr); chk2(type, sr, yv)
      } else {
        countR(yv0$yi, d); countR(sqrt(yv0$vi), d)
        yv <- list(yi = r_app(yv0$yi, d), vi = r_app(sqrt(yv0$vi), d)^2)
      }
      p <- pool_ee(yv$yi, yv$vi); chk1(p, yv)
      delta <- p$est - p0$est
      und <- is.na(delta)
      ri <- ri + 1
      rows[[ri]] <- data.frame(
        ma_id = if (UNITB) sprintf("%s__G%s.A%d", rid, gv, as.integer(an)) else sprintf("%s__A%d", rid, as.integer(an)),
        review_id = rid, analysis_number = as.integer(an),
        data_type = type, k = k, scenario = SCEN[[scn]],
        rounding_mode = if (m$mode == "adaptive") "adaptive" else sprintf("fixed_%ddp", d), declared_dp = d,
        truth_pooled = p0$est, rounded_pooled = p$est, delta = delta,
        exceeds_fixed = und || abs(delta) >= 0.005, exceeds_adaptive = und || abs(delta) >= 0.5 * 10^(-d),
        truth_reason = p0$reason, rounded_reason = p$reason,
        n_valid_truth = sum(is.finite(yv0$yi) & !is.na(yv0$vi)), stringsAsFactors = FALSE)
    }
  }
}
out <- do.call(rbind, rows)
write.csv(out, out_csv, row.names = FALSE)
scd <- data.frame(check = c("S1 metafor EE vs closed form (1e-12)", "S2 escalc vs closed form yi/vi (1e-12)",
                            "S3 metafor refusal consistent with inputs"),
                  n = c(sc$S1_n, sc$S2_n, sc$S3_n), failed = c(sc$S1_fail, sc$S2_fail, sc$S3_fail),
                  max_relerr = c(sc$S1_max, sc$S2_max, NA))
write.csv(scd, sc_csv, row.names = FALSE)
writeLines(toJSON(list(round_R_vs_app_n = sc$roundR_n, round_R_vs_app_differ = sc$roundR_diff,
                       rows_with_missing_analysis_number = sc$na_analysis_rows, oracle_rows = nrow(out),
                       oracle_MAs = length(unique(out$ma_id)), files = length(files)), auto_unbox = TRUE, pretty = TRUE),
           sub("[.]csv$", "-meta.json", sc_csv))
cat(sprintf("oracle: %d files, %d MAs, %d rows; S1 %d/%d S2 %d/%d S3 %d/%d\n", length(files), length(unique(out$ma_id)),
            nrow(out), sc$S1_n - sc$S1_fail, sc$S1_n, sc$S2_n - sc$S2_fail, sc$S2_n, sc$S3_n - sc$S3_fail, sc$S3_n))
