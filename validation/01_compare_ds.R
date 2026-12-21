# ---------------------------------------------------------------------------- #
# Validation | DS against pharmaversesdtm::ds
#
# Inputs: question_1_sdtm/ds.csv, pharmaversesdtm::ds
# Output: validation/01_compare_ds.txt
#
# Rules:
#   - BASE is the reference; COMPARE is the Question 1 dataset.
#   - Comparison A uses USUBJID and DSSEQ. DSSEQ is assigned by
#     different sort rules, so the same key can point to different events.
#   - Comparison B uses USUBJID and DSTERM, which is unique in both datasets
#     and comes from the collected data. DSSEQ is then compared as a value.
#   - strict_numeric = FALSE: a CSV does not keep integer and double types.
#
# Run from the repository root.

out <- "validation/01_compare_ds.txt"

ref <- as.data.frame(pharmaversesdtm::ds)
ours <- utils::read.csv(
  "question_1_sdtm/ds.csv", na.strings = c("", "NA")
)

# Both candidate keys must be unique on both sides
key_a <- c("USUBJID", "DSSEQ")
key_b <- c("USUBJID", "DSTERM")
dups <- c(
  A_reference = sum(duplicated(ref[key_a])),
  A_ours = sum(duplicated(ours[key_a])),
  B_reference = sum(duplicated(ref[key_b])),
  B_ours = sum(duplicated(ours[key_b]))
)

cmp_a <- diffdf::diffdf(
  ref, ours, keys = key_a, strict_numeric = FALSE, suppress_warnings = TRUE
)
cmp_b <- diffdf::diffdf(
  ref, ours, keys = key_b, strict_numeric = FALSE, suppress_warnings = TRUE
)

# DSSEQ differences: are they confined to records with tied dates?
both <- dplyr::inner_join(
  dplyr::select(ref, USUBJID, DSTERM, DSSTDTC, SEQ_REF = DSSEQ),
  dplyr::select(ours, USUBJID, DSTERM, SEQ_OURS = DSSEQ),
  by = key_b
) |>
  dplyr::group_by(USUBJID, DSSTDTC) |>
  dplyr::mutate(TIED = dplyr::n() > 1) |>
  dplyr::ungroup()
seq_diff <- dplyr::filter(both, SEQ_REF != SEQ_OURS)

# ---------------------------------------------------------------------------- #
# Save
writeLines(utils::capture.output({
  cat("DS AGAINST pharmaversesdtm::ds (BASE = reference, COMPARE = ours)\n")
  cat("\nDuplicate keys (expected 0):\n")
  print(dups)
  cat("\nVariables only in the reference: ",
      toString(setdiff(names(ref), names(ours))),
      "\nVariables only in ours: ",
      toString(setdiff(names(ours), names(ref))), "\n", sep = "")
  cat("\nDSSEQ differences when matched on USUBJID and DSTERM\n")
  cat("  records: ", nrow(seq_diff), "; subjects: ",
      dplyr::n_distinct(seq_diff$USUBJID),
      "; on tied DSSTDTC: ", sum(seq_diff$TIED), "\n", sep = "")
  cat("\n==== COMPARISON B (main): keys USUBJID, DSTERM ====\n")
  print(cmp_b, row_limit = NULL)
  cat("\n==== COMPARISON A (sequence key): keys USUBJID, DSSEQ ====\n")
  cat("First 10 differences per variable are listed.\n")
  print(cmp_a, row_limit = 10)
}), out)
