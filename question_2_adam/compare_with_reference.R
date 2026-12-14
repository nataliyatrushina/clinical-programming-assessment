# ---------------------------------------------------------------------------- #
# Question 2 | Comparison of ADSL treatment variables with the reference
#
# Purpose: reproducible check that the derived treatment start and end
#   variables agree with the pharmaverse reference ADSL.
#
# Inputs:
#   - question_2_adam/adsl.rds: ADSL from create_adsl.R
#   - pharmaverseadam::adsl: reference ADSL
#
# Outputs:
#   - number of differences per variable, printed to the console; the
#     script stops with an error if any count is non-zero
#
# Rules:
#   - Variables compared: TRTSDTM, TRTSTMF, TRTEDTM, TRTETMF.
#   - Records are matched by USUBJID with a full join, so a subject present
#     on only one side counts as a difference for every variable.
#   - Two values agree if they are equal or both missing.
#   - Datetimes are compared as instants with ==, so the time zone
#     attribute does not affect the result. Both datasets store them in UTC.

# ---------------------------------------------------------------------------- #
# Inputs
vars <- c("TRTSDTM", "TRTSTMF", "TRTEDTM", "TRTETMF")

ours <- readRDS("question_2_adam/adsl.rds") |>
  dplyr::select(USUBJID, dplyr::all_of(vars))

ref <- pharmaverseadam::adsl |>
  dplyr::select(USUBJID, dplyr::all_of(vars))

# Check: subjects on each side
c(ours = nrow(ours), reference = nrow(ref))

# ---------------------------------------------------------------------------- #
# Comparison
# Full join by USUBJID; a variable differs when exactly one side is missing
# or both are present and unequal.
both <- dplyr::full_join(
  ours, ref,
  by = "USUBJID",
  suffix = c(".ours", ".ref"),
  relationship = "one-to-one"
)

n_diff <- vapply(
  vars,
  \(v) {
    x <- both[[paste0(v, ".ours")]]
    y <- both[[paste0(v, ".ref")]]
    sum(xor(is.na(x), is.na(y)) | (!is.na(x) & !is.na(y) & x != y))
  },
  integer(1)
)

# Check: differences per variable (all expected to be 0)
n_diff

# ---------------------------------------------------------------------------- #
# Result
if (any(n_diff > 0)) {
  stop(
    "ADSL differs from pharmaverseadam::adsl: ",
    paste0(names(n_diff), " = ", n_diff, collapse = ", ")
  )
}

cat(
  "No differences from pharmaverseadam::adsl in",
  paste(vars, collapse = ", "),
  "across", nrow(both), "subjects.\n"
)
