if (getRversion() < "4.2.0") stop("R 4.2.0 or later is required.")
packages <- c(
  "sdtm.oak", "pharmaverseraw", "admiral", "pharmaversesdtm",
  "pharmaverseadam", "dplyr", "tidyr", "gt", "gtsummary", "ggplot2", "testthat"
)

# Set R_LIBS=.Rlib before launching R to reuse local installations.
dir.create(".Rlib", showWarnings = FALSE)
.libPaths(c(".Rlib", .libPaths()))
missing <- setdiff(packages, rownames(installed.packages()))
if (length(missing) && "--install" %in% commandArgs(TRUE)) {
  install.packages(missing, lib = ".Rlib", repos = "https://cloud.r-project.org")
}

available <- vapply(packages, requireNamespace, logical(1), quietly = TRUE)
versions <- vapply(packages, function(pkg) {
  if (!available[[pkg]]) return("unavailable")
  as.character(packageVersion(pkg))
}, character(1))
report <- c(paste(packages, versions), "", capture.output(sessionInfo()))
writeLines(report, "session-info.txt")
print(versions)
if (!all(available)) stop("Dependencies unavailable. See session-info.txt.")
