# Builds corpus/corpus.json (23 datasets), corpus/mc_a.json and corpus/mc_b.json as pre-registered (PREREG s1, s2).
# Run from the archive root:  Rscript --no-environ R/build_corpus.R
source("R/common.R")
OUT <- Sys.getenv("P64_OUT", ".")   # validate.R rebuilds into a temporary folder and compares
suppressPackageStartupMessages({ library(metafor); library(metadat) })

ds <- list()
add <- function(id, yi, vi, note) ds[[length(ds) + 1]] <<- list(id = id, yi = as.numeric(yi), vi = as.numeric(vi), note = note)

# B1-B5: the five datasets embedded in the ATLAS page (DATASETS), values exactly as embedded
html <- paste(readLines("app/original/atlas/index.html", warn = FALSE, encoding = "UTF-8"), collapse = "\n")
for (key in c("bcg", "warfarin", "statins", "magnesium", "sdd")) {
  m <- regmatches(html, regexpr(paste0("\\b", key, ":\\{name:'[^']*',yi:\\[[^]]*\\],vi:\\[[^]]*\\]"), html))
  stopifnot(length(m) == 1)
  num <- function(tag) as.numeric(strsplit(sub(paste0(".*", tag, ":\\[([^]]*)\\].*"), "\\1", m), ",")[[1]])
  add(paste0("B", match(key, c("bcg", "warfarin", "statins", "magnesium", "sdd")), "_", key), num("yi"), num("vi"),
      paste("ATLAS page DATASETS", key))
}

# E1: ALLMETA page example (est, se)
h2 <- paste(readLines("app/original/allmeta/spec-collapse/index.html", warn = FALSE, encoding = "UTF-8"), collapse = "\n")
ex <- regmatches(h2, regexpr("var EXAMPLE = \\[[\\s\\S]*?\\]", h2, perl = TRUE))
pairs <- regmatches(ex, gregexpr("-?[0-9.]+\\s*,\\s*[0-9.]+", ex))[[1]]
stopifnot(length(pairs) >= 3)
est <- as.numeric(sub(",.*", "", pairs)); se <- as.numeric(sub(".*,", "", pairs))
add("E1_allmeta_example", est, se^2, "ALLMETA page EXAMPLE (est, se); vi = se^2")

# W1: worked example, metadat help-page example for dat.axfors2021, hydroxychloroquine subset
d <- escalc(measure = "OR", ai = hcq_arm_event, n1i = hcq_arm_total, ci = control_arm_event, n2i = control_arm_total,
            data = dat.axfors2021)
d <- d[d$hcq_cq == "hcq", ]
add("W1_axfors2021_hcq", d$yi, d$vi, "dat.axfors2021 hcq, escalc OR defaults (metadat Rd example)")

# C1-C14 constructed
set.seed(64001)
ks <- c(2, 3, 4, 5, 6, 8, 11, 13, 14, 16, 21, 31, 41, 60)
t2s <- c(0, 0.04, 0.2); mus <- c(0, 0.3, -0.5)
for (j in seq_along(ks)) {
  k <- ks[j]; t2 <- t2s[(j - 1) %% 3 + 1]; mu <- mus[(j - 1) %% 3 + 1]
  vi <- runif(k, 0.01, 0.30); th <- rnorm(k, mu, sqrt(t2)); yi <- rnorm(k, th, sqrt(vi))
  add(sprintf("C%d_k%d", j, k), yi, vi, sprintf("constructed k=%d tau2=%g mu=%g", k, t2, mu))
}
# C15, C16 funnel asymmetry
set.seed(64016)
vi <- runif(40, 0.005, 0.25); yi <- rnorm(40, rnorm(40, 0.2, sqrt(0.02)), sqrt(vi))
keep <- (yi / sqrt(vi) > 1) | (runif(40) < 0.3)
add("C15_asym", yi[keep], vi[keep], "asymmetric funnel (selection on yi/se > 1)")
add("C16_asym_flip", -yi[keep], vi[keep], "C15 with signs flipped")
stopifnot(length(ds) == 23)
write_json_exact(ds, file.path(OUT, "corpus/corpus.json"))

# MC-A: fixed-effect data, k = 10 known variances, R = 10000
vA <- c(0.0154, 0.0200, 0.0312, 0.0356, 0.0368, 0.0393, 0.0512, 0.0628, 0.0636, 0.1946)
set.seed(64101)
Y <- matrix(rnorm(10000 * 10, 0, rep(sqrt(vA), each = 10000)), nrow = 10000)
set.seed(64102)
allp <- t(combn(10, 2)); pairs2 <- allp[sample(nrow(allp), 25), , drop = FALSE]
subsets <- c(list(1:10), lapply(1:10, function(i) setdiff(1:10, i)), lapply(1:25, function(r) setdiff(1:10, pairs2[r, ])))
write_json_exact(list(vi = vA, y = unname(lapply(seq_len(nrow(Y)), function(r) Y[r, ])),
                      subsets = lapply(subsets, function(s) s - 1L)), file.path(OUT, "corpus/mc_a.json"))

# MC-B: random-effects data, 9 scenarios x 2000
vT <- c(0.0154, 0.0200, 0.0312, 0.0356, 0.0368, 0.0393, 0.0512, 0.0628, 0.0636, 0.1946, 0.2252, 0.3256)
sc <- expand.grid(tau2 = c(0, 0.05, 0.10), k = c(5, 10, 20))[, c("k", "tau2")]
mcb <- list()
for (s in seq_len(nrow(sc))) {
  set.seed(64200 + s)
  k <- sc$k[s]; t2 <- sc$tau2[s]
  reps <- lapply(1:2000, function(r) {
    vi <- sample(vT, k, replace = TRUE); th <- rnorm(k, 0, sqrt(t2)); yi <- rnorm(k, th, sqrt(vi))
    list(yi = yi, vi = vi)
  })
  mcb[[s]] <- list(scenario = s, k = k, tau2 = t2, mu = 0, reps = reps)
}
write_json_exact(mcb, file.path(OUT, "corpus/mc_b.json"))
cat("corpus: 23 datasets; mc_a 10000 reps x 36 subsets; mc_b 9 x 2000\n")
