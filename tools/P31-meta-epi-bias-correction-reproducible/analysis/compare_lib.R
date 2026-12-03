# Shared comparison helpers for validate.R
RMA_FIELDS <- c("beta", "se", "zval", "pval", "ci.lb", "ci.ub", "tau2", "se.tau2", "I2", "H2", "QE", "QEp",
                "QM", "QMp", "k", "k0", "p", "dfs", "yi", "vi")
LM_FIELDS  <- c("coefficients", "residuals", "fitted.values", "df.residual")

flatten <- function(x, path = "") {
  out <- list()
  add <- function(p, val) {
    if (is.factor(val)) val <- as.character(val)
    if (is.logical(val)) val <- as.integer(val)
    if (is.numeric(val) || is.character(val)) {
      val <- as.vector(val)
      nm <- if (length(val) == 1) p else paste0(p, "[", seq_along(val), "]")
      for (i in seq_along(val)) out[[nm[i]]] <<- val[i]
    }
  }
  if (inherits(x, "rma")) {
    for (f in intersect(RMA_FIELDS, names(x))) add(paste0(path, "$", f), x[[f]])
  } else if (inherits(x, "lm")) {
    for (f in LM_FIELDS) add(paste0(path, "$", f), x[[f]])
    add(paste0(path, "$confint"), confint(x))
    add(paste0(path, "$coefP"), summary(x)$coefficients)
  } else if (is.data.frame(x)) {
    for (cn in names(x)) add(paste0(path, "$", cn), x[[cn]])
  } else if (inherits(x, "table")) {
    add(paste0(path, "$table"), as.vector(x))
  } else if (is.list(x)) {
    for (nm in names(x)) out <- c(out, flatten(x[[nm]], paste0(path, "$", nm)))
  } else add(path, x)
  out
}

# iterative (REML / optimiser-dependent) leaves get the 1e-6 tolerance; everything else 1e-9
is_iterative <- function(path) grepl("ma_standard|ma_hartung|hartung|prediction_interval|trim_and_fill|\\$ma\\$|comparison_table\\$(RoR|CI_|P_value)\\[[12]\\]|power", path)

cmp_leaf <- function(path, ref, got, tol) {
  if (is.character(ref) || is.character(got))
    return(data.frame(path = path, ref = as.character(ref), got = as.character(got), diff = NA, tol = 0,
                      pass = identical(as.character(ref), as.character(got))))
  if (is.na(ref) && is.na(got)) return(data.frame(path = path, ref = NA, got = NA, diff = 0, tol = tol, pass = TRUE))
  d <- abs(got - ref) / max(1, abs(ref))
  data.frame(path = path, ref = format(ref, digits = 17), got = format(got, digits = 17), diff = d, tol = tol,
             pass = isTRUE(d <= tol))
}

compare_objects <- function(ref, got, label) {
  fr <- flatten(ref, label); fg <- flatten(got, label)
  keys <- union(names(fr), names(fg))
  rows <- lapply(keys, function(p) {
    if (!(p %in% names(fr)) || !(p %in% names(fg)))
      return(data.frame(path = p, ref = if (p %in% names(fr)) format(fr[[p]]) else "<absent>",
                        got = if (p %in% names(fg)) format(fg[[p]]) else "<absent>", diff = NA, tol = 0, pass = FALSE))
    cmp_leaf(p, fr[[p]], fg[[p]], if (is_iterative(p)) 1e-6 else 1e-9)
  })
  do.call(rbind, rows)
}
