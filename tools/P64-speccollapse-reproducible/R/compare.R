# Scores captured app output against refs/oracle.json (PREREG s1). Sourced by validate.R.
ENGINES <- c(allmeta = "allmeta", atlas = "atlas", python = "atlas")   # engine -> oracle grid

score_engine <- function(engine, cap, ref) {
  grid <- ENGINES[[engine]]
  N <- 0; for (item in names(ref)) N <- N + 10 + 4 * length(ref[[item]][[grid]]$specs)
  c_item <- character(N); c_q <- character(N); c_s <- integer(N); c_lab <- character(N)
  c_app <- character(N); c_ref <- character(N); c_tol <- numeric(N); c_nd <- numeric(N); c_ok <- logical(N)
  i <- 0
  add <- function(item, q, s, app, r, tol, label = "") {
    if (is.character(r)) {
      ok <- !is.null(app) && identical(as.character(app), r); nd <- if (ok) 0 else Inf
    } else {
      a <- if (is.null(app)) NA_real_ else as.numeric(app); nd <- abs(a - r) / max(1, abs(r))
      ok <- is.finite(nd) && nd <= tol
    }
    i <<- i + 1
    c_item[i] <<- item; c_q[i] <<- q; c_s[i] <<- s; c_lab[i] <<- label
    c_app[i] <<- if (is.null(app)) NA_character_ else format(app, digits = 17)
    c_ref[i] <<- if (is.character(r)) r else format(r, digits = 17)
    c_tol[i] <<- tol; c_nd[i] <<- nd; c_ok[i] <<- ok
  }
  for (item in names(ref)) {
    R <- ref[[item]][[grid]]; A <- cap[[item]]
    tolS <- function(lab) if (engine != "allmeta" && grepl("REML", lab)) 1e-7 else 1e-9
    tolA <- if (engine == "allmeta") 1e-9 else 1e-7
    add(item, "n_specs", NA_integer_, A$n, as.character(R$n), 0)
    for (s in seq_along(R$specs)) {
      rs <- R$specs[[s]]; as <- if (!is.null(A) && s <= length(A$specs)) A$specs[[s]] else NULL
      for (q in c("theta", "v", "lo", "hi")) add(item, paste0("spec_", q), s, as[[q]], num(rs[[q]]), tolS(rs$label), rs$label)
    }
    for (q in c("theta", "lo", "hi")) {
      add(item, paste0("naive_", q), NA_integer_, A$naive[[q]], num(R$naive[[q]]), tolA)
      add(item, paste0("wl_", q), NA_integer_, A$wl[[q]], num(R$wl[[q]]), tolA)
    }
    add(item, "concordance_pct", NA_integer_, A$pct, num(R$pct), 1e-9)
    add(item, "naive_verdict", NA_integer_, A$naive$verdict, R$naive$verdict, 0)
    add(item, "wl_verdict", NA_integer_, A$wl$verdict, R$wl$verdict, 0)
  }
  stopifnot(i == N)
  data.frame(engine = engine, item = c_item, quantity = c_q, spec = c_s, label = c_lab, app = c_app, ref = c_ref,
             tol = c_tol, normdiff = c_nd, pass = c_ok, stringsAsFactors = FALSE)
}
