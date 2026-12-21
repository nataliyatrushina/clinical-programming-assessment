# ---------------------------------------------------------------------------- #
# Validation | ADSL against pharmaverseadam::adsl, all shared variables
#
# Extends question_2_adam/compare_with_reference.R, which covers four
# treatment variables and is left unchanged.
#
# Inputs: question_2_adam/adsl.rds, pharmaverseadam::adsl,
#   pharmaversesdtm (vs, ae, ds, lb) to trace the last known alive date
# Output: validation/02_compare_adsl.txt
#
# Rules:
#   - BASE is the reference; COMPARE is the Question 2 dataset.
#   - Shared variables are those with the same name in both datasets.
#   - LSTAVLDT (ours) and LSTALVDT (reference) hold the same concept under
#     different names, so they are compared separately.
#
# Run from the repository root.

out <- "validation/02_compare_adsl.txt"

ref <- as.data.frame(pharmaverseadam::adsl)
ours <- as.data.frame(readRDS("question_2_adam/adsl.rds"))
shared <- intersect(names(ours), names(ref))

cmp <- diffdf::diffdf(
  ref[shared], ours[shared],
  keys = "USUBJID", suppress_warnings = TRUE
)

# ---------------------------------------------------------------------------- #
# Last known alive date, compared under the reference name
cmp_alive <- diffdf::diffdf(
  dplyr::select(ref, USUBJID, LSTALVDT),
  dplyr::select(ours, USUBJID, LSTALVDT = LSTAVLDT),
  keys = "USUBJID", suppress_warnings = TRUE
)

# Latest complete date per subject from each source. Recalculated without
# admiral, so that it is independent of the Question 2 code.
latest <- function(data, var, keep = rep(TRUE, nrow(data))) {
  dtc <- substr(data[[var]], 1, 10)
  dtc[!grepl("^\\d{4}-\\d{2}-\\d{2}$", dtc) | !keep] <- NA
  per_subject <- data.frame(USUBJID = data$USUBJID, DT = as.Date(dtc)) |>
    dplyr::filter(!is.na(DT)) |>
    dplyr::summarise(DT = max(DT), .by = USUBJID)
  per_subject$DT[match(ours$USUBJID, per_subject$USUBJID)]
}
vs <- pharmaversesdtm::vs
has_result <- !is.na(vs$VSSTRESN) | !(is.na(vs$VSSTRESC) | vs$VSSTRESC == "")

src <- data.frame(
  USUBJID = ours$USUBJID,
  ARM = ours$ARM,
  OURS = ours$LSTAVLDT,
  REF = ref$LSTALVDT[match(ours$USUBJID, ref$USUBJID)],
  DTHDT = ref$DTHDT[match(ours$USUBJID, ref$USUBJID)],
  VS = latest(vs, "VSDTC", has_result),
  DS = latest(pharmaversesdtm::ds, "DSSTDTC"),
  AEST = latest(pharmaversesdtm::ae, "AESTDTC"),
  AEEN = latest(pharmaversesdtm::ae, "AEENDTC"),
  LB = latest(pharmaversesdtm::lb, "LBDTC"),
  TRT = as.Date(ours$TRTEDTM)
) |>
  dplyr::mutate(
    RULE_OURS = pmax(VS, AEST, DS, TRT, na.rm = TRUE),
    RULE_REF = pmax(AEST, AEEN, LB, TRT, na.rm = TRUE)
  )
n_mismatch <- function(x, y) {
  sum(xor(is.na(x), is.na(y)) | (!is.na(x) & !is.na(y) & x != y))
}

# Differences by direction and by the source that gives our date
later <- dplyr::filter(src, OURS > REF)
earlier <- dplyr::filter(src, OURS < REF)
no_ref <- dplyr::filter(src, is.na(REF))
from_ds <- dplyr::filter(later, DS == OURS)
ds_only <- dplyr::filter(from_ds, is.na(VS) | VS != OURS)
ds_events <- pharmaversesdtm::ds |>
  as.data.frame() |>
  dplyr::inner_join(
    dplyr::select(ds_only, USUBJID, OURS, REF), by = "USUBJID"
  ) |>
  dplyr::filter(DSSTDTC == as.character(OURS)) |>
  dplyr::select(USUBJID, DSDECOD, DSSTDTC, REF)

# Variables without a label in the Question 2 dataset
no_label <- names(ours)[
  vapply(ours, \(x) is.null(attr(x, "label")), logical(1))
]

# ---------------------------------------------------------------------------- #
# Save
writeLines(utils::capture.output({
  cat("ADSL AGAINST pharmaverseadam::adsl",
      "(BASE = reference, COMPARE = ours)\n")
  cat("\nShared variables (", length(shared), "):\n", sep = "")
  print(shared)
  cat("\nOnly in ours:\n")
  print(setdiff(names(ours), names(ref)))
  cat("\nOnly in the reference:\n")
  print(setdiff(names(ref), names(ours)))
  cat("\nVariables without a label in ours:\n")
  print(no_label)
  cat("\n==== SHARED VARIABLES: key USUBJID ====\n")
  print(cmp, row_limit = NULL)
  cat("\n==== LAST KNOWN ALIVE DATE: LSTALVDT (BASE), LSTAVLDT (COMPARE) ====\n")
  cat("Ours later: ", nrow(later), "; ours earlier: ", nrow(earlier),
      "; reference missing: ", nrow(no_ref), "\n", sep = "")
  cat("Arms where the reference is missing:\n")
  print(table(no_ref$ARM))
  cat("Mismatches, ours against max(VS, AE start, DS, TRTEDTM): ",
      n_mismatch(src$RULE_OURS, src$OURS), "\n", sep = "")
  cat("Mismatches, reference against max(AE start, AE end, LB, TRTEDTM): ",
      n_mismatch(src$RULE_REF, src$REF), "\n", sep = "")
  cat("Ours after the death date: ",
      sum(src$OURS > src$DTHDT, na.rm = TRUE), "\n", sep = "")
  cat("\nLater dates that equal a DS date: ", nrow(from_ds),
      "; of these without a VS result on that date: ", nrow(ds_only),
      "\n", sep = "")
  cat("DS records behind the dates without a VS result:\n")
  print(ds_events)
  cat("\nSubjects where ours is earlier:\n")
  print(dplyr::select(earlier, USUBJID, OURS, REF, AEEN, LB))
  cat("\n")
  print(cmp_alive, row_limit = NULL)
  cat("\n==== ITTFL (ours only) against ARM and reference SAFFL ====\n")
  print(as.data.frame(dplyr::count(
    data.frame(
      ARM = ours$ARM, ITTFL = ours$ITTFL,
      SAFFL = ref$SAFFL[match(ours$USUBJID, ref$USUBJID)],
      ARMNRS = ours$ARMNRS
    ),
    ARM, ARMNRS, ITTFL, SAFFL
  )))
}), out)
