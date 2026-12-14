# ---------------------------------------------------------------------------- #
# Question 1 | Disposition flow (CONSORT-style) from the derived DS domain
#
# Purpose: count subjects at each disposition step and write them as a
#   Mermaid flowchart, which GitHub renders directly in the README.
#   Counts are computed from ds.csv, not typed by hand.
#
# Inputs:
#   - question_1_sdtm/ds.csv: DS dataset from 01_create_ds_domain_v3.R
#     (read relative to the working directory, the project root)
#
# Outputs:
#   - question_1_sdtm/disposition_flow.md: Mermaid block for the README
#   - the same block printed to the console
#
# Rules:
#   - Screened: all subjects in DS.
#   - Randomised: subjects with the RANDOMIZED protocol milestone.
#   - Final status: the single DSCAT = "DISPOSITION EVENT" record per subject;
#     discontinued = randomised subjects not COMPLETED, by DSDECOD.

# ---------------------------------------------------------------------------- #
# Counts
ds <- utils::read.csv("question_1_sdtm/ds.csv")

# Final status: one disposition event per subject (milestones such as
# RANDOMIZED and other events are excluded)
disp <- dplyr::filter(ds, DSCAT == "DISPOSITION EVENT")
stopifnot(!anyDuplicated(disp$USUBJID))

n_screened <- dplyr::n_distinct(ds$USUBJID)
n_screenfail <- sum(disp$DSDECOD == "SCREEN FAILURE")
n_random <- dplyr::n_distinct(ds$USUBJID[ds$DSDECOD == "RANDOMIZED"])
n_complete <- sum(disp$DSDECOD == "COMPLETED")

reasons <- disp |>
  dplyr::filter(!DSDECOD %in% c("SCREEN FAILURE", "COMPLETED")) |>
  dplyr::count(DSDECOD, sort = TRUE)
n_disc <- sum(reasons$n)

# Totals must add up; the script stops if an assumption does not hold
stopifnot(
  n_screenfail + n_random == n_screened,
  n_complete + n_disc == n_random
)

reason_lines <- paste0(
  tools::toTitleCase(tolower(reasons$DSDECOD)), ": ", reasons$n,
  collapse = "<br/>"
)

mermaid <- c(
  "```mermaid",
  "flowchart TD",
  sprintf(
    '  A["Screened<br/>n = %d"] --> B["Screen failure<br/>n = %d"]',
    n_screened, n_screenfail
  ),
  sprintf('  A --> C["Randomised<br/>n = %d"]', n_random),
  sprintf('  C --> D["Completed<br/>n = %d"]', n_complete),
  sprintf('  C --> E["Discontinued<br/>n = %d"]', n_disc),
  # Dotted link: the reasons annotate E and are not a further step
  sprintf('  E -.- F["Reasons<br/>%s"]', reason_lines),
  "```"
)

writeLines(mermaid, "question_1_sdtm/disposition_flow.md")
cat(mermaid, sep = "\n")
