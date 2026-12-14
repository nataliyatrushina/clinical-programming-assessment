# ---------------------------------------------------------------------------- #
# Question 3 | Summary table of treatment-emergent adverse events
#
# Purpose: FDA Table 10 style summary of subjects with treatment-emergent
#   AEs, by system organ class and preferred term, with {gtsummary}.
#
# Inputs:
#   - pharmaverseadam::adae: adverse events (AESOC, AETERM, TRTEMFL)
#   - pharmaverseadam::adsl: subjects and actual arm (denominators)
#
# Outputs:
#   - question_3_tlg/ae_summary_table.html
#
# Rules:
#   - Treatment-emergent AEs only (TRTEMFL == "Y").
#   - Subjects, not events, are counted: n (%) per arm and in total.
#   - Denominators (N) come from ADSL, so subjects without AEs are included.
#     Screen failures are excluded (never treated).
#   - Rows: an overall "Treatment Emergent AEs" row, then AESOC with nested
#     AETERM, both sorted by descending frequency.

# ---------------------------------------------------------------------------- #
# Inputs
# Denominator population: all treated subjects (screen failures excluded).
adsl <- pharmaverseadam::adsl |>
  dplyr::filter(ACTARM != "Screen Failure")

adae <- pharmaverseadam::adae |>
  dplyr::filter(TRTEMFL == "Y")

# Check: column Ns (expected Placebo 86, High Dose 72, Low Dose 96)
dplyr::count(adsl, ACTARM)

# ---------------------------------------------------------------------------- #
# Hierarchical table
# One count per subject at each level (overall, SOC, term), within ACTARM.
# The overall row counts subjects with at least one treatment-emergent AE.
tbl <- adae |>
  gtsummary::tbl_hierarchical(
    variables = c(AESOC, AETERM),
    by = ACTARM,
    id = USUBJID,
    denominator = adsl,
    overall_row = TRUE,
    label = list(..ard_hierarchical_overall.. = "Treatment Emergent AEs")
  ) |>
  gtsummary::add_overall(last = TRUE) |>
  gtsummary::sort_hierarchical(sort = "descending")

# Check: first rows of the table
utils::head(gtsummary::as_tibble(tbl), 5)

# ---------------------------------------------------------------------------- #
# Save
tbl |>
  gtsummary::as_gt() |>
  gt::gtsave("question_3_tlg/ae_summary_table.html")

# Check: file written
file.exists("question_3_tlg/ae_summary_table.html")
utils::sessionInfo()
