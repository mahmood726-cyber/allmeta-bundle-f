# Shared helpers. Fail-closed version checks: the archive was produced with exactly these versions.
lib <- Sys.getenv("P64_RLIB"); if (nzchar(lib)) .libPaths(c(lib, .libPaths()))
need <- c(metafor = "5.2.1", metadat = "1.6.0", jsonlite = "2.0.0")
if (as.character(getRversion()) != "4.6.0") stop("R 4.6.0 required, found ", getRversion())
for (p in names(need)) {
  v <- tryCatch(as.character(packageVersion(p)), error = function(e) NA_character_)
  if (is.na(v) || v != need[[p]]) stop(sprintf("%s %s required, found %s", p, need[[p]], v))
}
suppressPackageStartupMessages(library(jsonlite))
write_json_exact <- function(x, file) {
  dir.create(dirname(file), showWarnings = FALSE, recursive = TRUE)
  writeLines(toJSON(x, auto_unbox = TRUE, digits = I(17), null = "null", na = "null"), file, useBytes = TRUE)
}
read_json_list <- function(file) fromJSON(file, simplifyVector = FALSE)
num <- function(x) if (is.null(x)) NA_real_ else as.numeric(x)
