# ---------------------------------------------------------------------------- #
# Validation | Input data check before the comparisons
#
# Purpose: establish whether each dataset and its reference come from the same
#   input data.
#
# Inputs: pharmaverseraw::ds_raw, pharmaversesdtm (dm, ds, ae),
#   pharmaverseadam (adsl, adae)
#
# Output: validation/00_check_inputs.txt
#
# Run from the repository root.

out <- "validation/00_check_inputs.txt"

# Equal in every position, treating blank and missing as the same
same <- function(x, y) {
  x <- as.character(x)
  y <- as.character(y)
  x[x %in% ""] <- NA
  y[y %in% ""] <- NA
  identical(x, y)
}

# ---------------------------------------------------------------------------- #
# DS: raw records against pharmaversesdtm::ds, position by position.
# The raw values are converted here without using the Question 1 code.
raw <- pharmaverseraw::ds_raw
ref_ds <- pharmaversesdtm::ds
other <- !is.na(raw$OTHERSP)
raw_date <- function(x) format(as.Date(x, "%m-%d-%Y"), "%Y-%m-%d")
raw_dtc <- raw_date(raw$DSDTCOL)
raw_dtc <- ifelse(
  is.na(raw$DSTMCOL), raw_dtc, paste0(raw_dtc, "T", raw$DSTMCOL)
)
ds_check <- c(
  USUBJID = same(paste0("01-", raw$PATNUM), ref_ds$USUBJID),
  DSTERM = same(
    toupper(ifelse(other, raw$OTHERSP, raw$IT.DSTERM)), ref_ds$DSTERM
  ),
  DSDECOD = same(
    toupper(ifelse(other, raw$OTHERSP, raw$IT.DSDECOD)), ref_ds$DSDECOD
  ),
  VISIT = same(toupper(raw$INSTANCE), ref_ds$VISIT),
  DSSTDTC = same(raw_date(raw$IT.DSSTDAT), ref_ds$DSSTDTC),
  DSDTC = same(raw_dtc, ref_ds$DSDTC)
)

# ---------------------------------------------------------------------------- #
# ADSL: DM variables in pharmaversesdtm::dm against pharmaverseadam::adsl
dm <- pharmaversesdtm::dm
ref_adsl <- pharmaverseadam::adsl
dm <- dm[match(ref_adsl$USUBJID, dm$USUBJID), ]
dm_vars <- intersect(names(dm), names(ref_adsl))
dm_check <- vapply(
  dm_vars, \(v) same(dm[[v]], ref_adsl[[v]]), logical(1)
)

# ---------------------------------------------------------------------------- #
# ADAE: source records in pharmaversesdtm::ae against pharmaverseadam::adae
ae <- pharmaversesdtm::ae
adae <- pharmaverseadam::adae
ae <- ae[
  match(paste(adae$USUBJID, adae$AESEQ), paste(ae$USUBJID, ae$AESEQ)),
]
ae_vars <- c("AETERM", "AEDECOD", "AESOC", "AESTDTC", "AEENDTC", "AESEV")
ae_check <- vapply(ae_vars, \(v) same(ae[[v]], adae[[v]]), logical(1))

pkgs <- c(
  "pharmaverseraw", "pharmaversesdtm", "pharmaverseadam", "admiral", "diffdf"
)
versions <- vapply(
  pkgs, \(p) as.character(utils::packageVersion(p)), character(1)
)

# ---------------------------------------------------------------------------- #
# Save
writeLines(utils::capture.output({
  cat("INPUT CHECK BEFORE THE COMPARISONS\n", R.version.string, "\n", sep = "")
  print(versions)
  cat("\nDS: raw source used by the Question 1 script: pharmaverseraw::ds_raw\n")
  cat("Records in raw / reference: ", nrow(raw), " / ", nrow(ref_ds), "\n",
      sep = "")
  cat("Raw column agrees with pharmaversesdtm::ds in every row, same order:\n")
  print(ds_check)
  cat("Populated DSSPID values in the reference (no raw column): ",
      sum(!is.na(ref_ds$DSSPID) & ref_ds$DSSPID != ""), "\n", sep = "")
  cat("\nADSL: subjects in DM / reference ADSL: ", nrow(pharmaversesdtm::dm),
      " / ", nrow(ref_adsl), "\n", sep = "")
  cat("DM variables identical in the reference ADSL: ", sum(dm_check), " of ",
      length(dm_check), "\n", sep = "")
  cat("\nADAE: records in AE / reference ADAE: ", nrow(pharmaversesdtm::ae),
      " / ", nrow(adae), "\n", sep = "")
  cat("AE variables identical in the reference ADAE:\n")
  print(ae_check)
}), out)
