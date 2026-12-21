# ---------------------------------------------------------------------------- #
# Validation | AE summary table against independently derived counts
#
# Inputs: question_3_tlg/ae_summary_table.html (committed table),
#   pharmaverseadam::adae, pharmaverseadam::adsl
# Output: validation/03_compare_ae_table.txt
#
# Rules:
#   - BASE holds the independent counts; COMPARE holds the counts read from
#     the HTML table, so the published values themselves are checked.
#   - Independent counts: TRTEMFL == "Y" and SAFFL == "Y"; distinct subjects
#     by actual treatment (TRT01A) and in total. No gtsummary is used.
#   - Levels: any event, system organ class (AESOC) and term (AETERM).
#   - The percentage shown must equal n / N within its rounding.
#
# Run from the repository root.

out <- "validation/03_compare_ae_table.txt"

# ---------------------------------------------------------------------------- #
# Counts as published. SOC rows are flush left; term rows are indented with
# non-breaking spaces. The header text is read from its own span, because the
# footnote mark that follows it would otherwise be read as a digit of N.
html <- xml2::read_html("question_3_tlg/ae_summary_table.html")
head_cells <- xml2::xml_text(xml2::xml_find_all(
  html,
  "//tr[contains(@class, 'gt_col_headings')]/th/span[@class='gt_from_md']"
))
arms <- trimws(sub("(?s)\\s*N = .*", "", head_cells[-1], perl = TRUE))
big_n <- as.integer(
  sub("(?s).*N = (\\d+).*", "\\1", head_cells[-1], perl = TRUE)
)

rows <- xml2::xml_find_all(html, "//tbody/tr[td[@headers='label']]")
cells <- t(vapply(
  rows, \(r) xml2::xml_text(xml2::xml_find_all(r, "./td")),
  character(length(arms) + 1)
))
label <- trimws(cells[, 1], whitespace = "[\\h\\v]")
level <- ifelse(label == cells[, 1], "SOC", "TERM")
level[label == "Treatment Emergent AEs"] <- "ANY"

# Each term belongs to the nearest SOC row above it
soc <- rep("-", length(label))
current <- "-"
for (i in seq_along(label)) {
  if (level[i] == "SOC") current <- label[i]
  if (level[i] != "ANY") soc[i] <- current
}

ours <- data.frame(
  LEVEL = rep(level, times = length(arms)),
  AESOC = rep(soc, times = length(arms)),
  AETERM = rep(ifelse(level == "TERM", label, "-"), times = length(arms)),
  ARM = rep(arms, each = nrow(cells)),
  CELL = as.vector(cells[, -1])
) |>
  dplyr::mutate(
    N_SUBJ = as.integer(sub(" .*", "", CELL)),
    PCT = sub(".*\\((.*)%\\).*", "\\1", CELL)
  )

# ---------------------------------------------------------------------------- #
# Independent counts
adsl <- dplyr::filter(pharmaverseadam::adsl, SAFFL == "Y")
adae <- pharmaverseadam::adae |>
  dplyr::filter(TRTEMFL == "Y", SAFFL == "Y")

with_total <- function(data) {
  dplyr::bind_rows(
    dplyr::mutate(data, ARM = TRT01A),
    dplyr::mutate(data, ARM = "Overall")
  )
}
events <- with_total(adae)
events <- dplyr::bind_rows(
  dplyr::mutate(events, LEVEL = "ANY", AESOC = "-", AETERM = "-"),
  dplyr::mutate(events, LEVEL = "SOC", AETERM = "-"),
  dplyr::mutate(events, LEVEL = "TERM")
)
ref_n <- with_total(adsl) |>
  dplyr::summarise(N = dplyr::n_distinct(USUBJID), .by = ARM)

# Every row by every arm, so that zero counts are compared as well
ref <- dplyr::distinct(events, LEVEL, AESOC, AETERM) |>
  dplyr::cross_join(dplyr::select(ref_n, ARM)) |>
  dplyr::left_join(
    dplyr::summarise(
      events,
      N_SUBJ = dplyr::n_distinct(USUBJID),
      .by = c(LEVEL, AESOC, AETERM, ARM)
    ),
    by = c("LEVEL", "AESOC", "AETERM", "ARM")
  ) |>
  dplyr::mutate(N_SUBJ = dplyr::coalesce(N_SUBJ, 0L))

# ---------------------------------------------------------------------------- #
# Comparisons. Labels are dropped because the HTML table has none.
keys <- c("LEVEL", "AESOC", "AETERM", "ARM")
plain <- function(data, vars) {
  data <- as.data.frame(data)[vars]
  data[] <- lapply(data, as.vector)
  data
}
cmp <- diffdf::diffdf(
  plain(ref, c(keys, "N_SUBJ")), plain(ours, c(keys, "N_SUBJ")),
  keys = keys, suppress_warnings = TRUE
)
cmp_n <- diffdf::diffdf(
  plain(ref_n, c("ARM", "N")), data.frame(ARM = arms, N = big_n),
  keys = "ARM", suppress_warnings = TRUE
)

pct <- ours |>
  dplyr::mutate(
    TRUE_PCT = 100 * N_SUBJ / big_n[match(ARM, arms)],
    HALF = ifelse(grepl(".", PCT, fixed = TRUE), 0.05, 0.5),
    OK = abs(suppressWarnings(as.numeric(PCT)) - TRUE_PCT) <= HALF + 1e-9
  )

by_arm <- dplyr::full_join(
  plain(ref, c(keys, "N_SUBJ")),
  dplyr::select(ours, dplyr::all_of(keys), OURS = N_SUBJ),
  by = keys
) |>
  dplyr::summarise(
    CELLS = dplyr::n(),
    DIFFERENT = sum(!(N_SUBJ == OURS) %in% TRUE),
    .by = c(LEVEL, ARM)
  )

# ---------------------------------------------------------------------------- #
# Save
writeLines(utils::capture.output({
  cat("AE TABLE AGAINST INDEPENDENT COUNTS",
      "(BASE = independent, COMPARE = table)\n")
  cat("\nRows read from the table:\n")
  print(table(level))
  cat("\nCells compared and different, by level and arm:\n")
  print(by_arm)
  cat("\nPercentages not consistent with n / N: ",
      sum(!(pct$OK %in% TRUE)), " of ", nrow(pct), "\n", sep = "")
  cat("AETERM differs from AEDECOD in ", sum(adae$AETERM != adae$AEDECOD),
      " of ", nrow(adae), " records\n", sep = "")
  cat("\n==== DENOMINATORS: key ARM ====\n")
  print(cmp_n)
  cat("\n==== SUBJECT COUNTS: keys LEVEL, AESOC, AETERM, ARM ====\n")
  print(cmp, row_limit = NULL)
}), out)
