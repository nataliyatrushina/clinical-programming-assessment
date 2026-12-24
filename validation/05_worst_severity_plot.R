# ---------------------------------------------------------------------------- #
# Validation | Patients by worst treatment-emergent adverse event severity
#
# Inputs: pharmaverseadam::adsl, pharmaverseadam::adae,
#   question_3_tlg/ae_summary_table.html (committed table, for a check)
# Outputs:
#   - validation/05_worst_severity_plot.txt: counts and result of each check
#   - validation/worst_severity_by_arm.png: one stacked 100% bar per arm
#
# Rules:
#   - Population: SAFFL == "Y" in ADSL, by actual arm (ACTARM). Arms are
#     shown in order of increasing dose.
#   - Events: TRTEMFL == "Y" in ADAE. Each patient is counted once, at the
#     most severe AESEV (MILD < MODERATE < SEVERE).
#   - Patients in the population without such an event form the group
#     "No adverse event".
#   - Percentages use N per arm and are rounded half up to whole numbers.
#   - The script stops at the first check that fails.
#
# Run from the repository root.

out_txt <- "validation/05_worst_severity_plot.txt"
out_png <- "validation/worst_severity_by_arm.png"

# Arms in order of increasing dose
arms <- c("Placebo", "Xanomeline Low Dose", "Xanomeline High Dose")
sev_levels <- c("MILD", "MODERATE", "SEVERE")
groups <- c("No adverse event", "Mild", "Moderate", "Severe")

# Record a check, or stop if it fails
checks <- character()
check <- function(description, passed) {
  if (!isTRUE(passed)) stop("Check failed: ", description, call. = FALSE)
  checks <<- c(checks, paste("PASS:", description))
}

# ---------------------------------------------------------------------------- #
# Population and events
pop <- pharmaverseadam::adsl |>
  dplyr::filter(SAFFL == "Y") |>
  dplyr::select(USUBJID, ACTARM) |>
  as.data.frame()

big_n <- table(factor(pop$ACTARM, levels = arms))

not_in_pop <- sort(setdiff(pharmaverseadam::adae$USUBJID, pop$USUBJID))

teae <- pharmaverseadam::adae |>
  dplyr::filter(TRTEMFL == "Y", USUBJID %in% pop$USUBJID) |>
  dplyr::select(USUBJID, AESEV) |>
  as.data.frame()

check(
  "one record per patient in the population",
  !anyDuplicated(pop$USUBJID)
)
check(
  "N per arm is 86, 96 and 72, with no other arm",
  identical(as.integer(big_n), c(86L, 96L, 72L)) && sum(big_n) == nrow(pop)
)
check(
  "AESEV is MILD, MODERATE or SEVERE in every treatment-emergent record",
  all(teae$AESEV %in% sev_levels)
)

# ---------------------------------------------------------------------------- #
# Worst severity, method 1: maximum of an ordered factor per subject
worst_1 <- teae |>
  dplyr::mutate(
    AESEV = factor(AESEV, levels = sev_levels, ordered = TRUE)
  ) |>
  dplyr::summarise(WORST = as.character(max(AESEV)), .by = USUBJID)

# Worst severity, method 2: sort by a numeric rank, keep the last record
sev_rank <- c(MILD = 1, MODERATE = 2, SEVERE = 3)
sorted <- teae[order(teae$USUBJID, sev_rank[teae$AESEV]), ]
worst_2 <- sorted[!duplicated(sorted$USUBJID, fromLast = TRUE), ]

# Group per patient, in the order of `pop`
to_group <- function(ids, worst) {
  group <- groups[-1][match(worst, sev_levels)][match(pop$USUBJID, ids)]
  group[is.na(group)] <- groups[1]
  group
}
group_1 <- to_group(worst_1$USUBJID, worst_1$WORST)
group_2 <- to_group(worst_2$USUBJID, worst_2$AESEV)

check(
  paste(
    "both methods give the same group for each of the", nrow(pop), "patients"
  ),
  identical(group_1, group_2)
)

# ---------------------------------------------------------------------------- #
# Counts per arm and group
counts <- pop |>
  dplyr::mutate(
    ACTARM = factor(ACTARM, levels = arms),
    GROUP = factor(group_1, levels = groups)
  ) |>
  dplyr::count(ACTARM, GROUP, name = "n", .drop = FALSE) |>
  dplyr::mutate(
    N = as.integer(big_n[as.character(ACTARM)]),
    pct = 100 * n / N,
    y_mid = cumsum(pct) - pct / 2,
    label = sprintf("%d (%d%%)", n, as.integer(floor(pct + 0.5))),
    .by = ACTARM
  )

group_sums <- as.integer(tapply(counts$n, counts$ACTARM, sum))
check(
  paste0(
    "the four groups add up to N in each arm (",
    paste(group_sums, collapse = ", "), ")"
  ),
  identical(group_sums, as.integer(big_n))
)

# "Treatment Emergent AEs" row, as published in the summary table
html <- xml2::read_html("question_3_tlg/ae_summary_table.html")
head_cells <- xml2::xml_text(xml2::xml_find_all(
  html,
  "//tr[contains(@class, 'gt_col_headings')]/th/span[@class='gt_from_md']"
))
table_arms <- trimws(sub("(?s)\\s*N = .*", "", head_cells[-1], perl = TRUE))
any_cells <- xml2::xml_text(xml2::xml_find_all(
  html,
  "//tbody/tr[td[normalize-space(.) = 'Treatment Emergent AEs']]/td"
))[-1]
table_any <- stats::setNames(as.integer(sub(" .*", "", any_cells)), table_arms)

with_event <- counts[counts$GROUP != groups[1], ]
any_event <- as.integer(tapply(with_event$n, with_event$ACTARM, sum))
check(
  "patients with any treatment-emergent event are 65, 84 and 68",
  identical(any_event, c(65L, 84L, 68L))
)
check(
  "these counts match the 'Treatment Emergent AEs' row of the summary table",
  identical(any_event, unname(table_any[arms]))
)

# ---------------------------------------------------------------------------- #
# Plot
fill_cols <- stats::setNames(
  c("#d9d9d9", "#84b9f3", "#2370cd", "#0e3d7e"), groups
)
# White text on dark segments, black text on light ones
text_cols <- stats::setNames(c("black", "black", "white", "white"), groups)

arm_labels <- stats::setNames(
  sprintf("%s\nN = %d", arms, as.integer(big_n)), arms
)

# Segments below min_inside (% of N) are too thin for a label, which is then
# placed beside the bar
min_inside <- 5
bar_width <- 0.5
labels_inside <- dplyr::filter(counts, pct >= min_inside)
labels_beside <- dplyr::filter(counts, pct < min_inside, n > 0)

p <- ggplot2::ggplot(counts, ggplot2::aes(x = ACTARM, y = pct)) +
  # Reversed stacking: no adverse event at the bottom, severe at the top
  ggplot2::geom_col(
    ggplot2::aes(fill = GROUP),
    position = ggplot2::position_stack(reverse = TRUE),
    width = bar_width, colour = "white", linewidth = 0.4
  ) +
  ggplot2::geom_text(
    data = labels_inside,
    ggplot2::aes(y = y_mid, label = label, colour = GROUP),
    size = 3.5,
    show.legend = FALSE
  ) +
  # White background, so that gridlines do not cross the text
  ggplot2::geom_label(
    data = labels_beside,
    ggplot2::aes(y = y_mid, label = label),
    size = 3.5,
    colour = "black",
    fill = "white",
    linewidth = 0,
    label.padding = ggplot2::unit(0.1, "lines"),
    hjust = 0,
    nudge_x = bar_width / 2 + 0.02
  ) +
  ggplot2::scale_fill_manual(
    values = fill_cols,
    guide = ggplot2::guide_legend(reverse = TRUE)
  ) +
  ggplot2::scale_colour_manual(values = text_cols) +
  ggplot2::scale_x_discrete(labels = arm_labels) +
  ggplot2::scale_y_continuous(
    breaks = seq(0, 100, 25),
    labels = \(x) paste0(x, "%"),
    expand = ggplot2::expansion(mult = c(0, 0.03))
  ) +
  ggplot2::labs(
    title = "Patients by worst treatment-emergent adverse event severity",
    subtitle = "Percentage of patients in each treatment arm",
    x = NULL,
    y = "Percentage of patients",
    fill = "Worst severity",
    caption = paste0(
      "Each patient is counted once, at the most severe treatment-emergent ",
      "adverse event.\n",
      "N = subjects in the safety population. ",
      "Percentages may not add up to 100% because of rounding."
    )
  ) +
  ggplot2::theme_minimal() +
  ggplot2::theme(
    text = ggplot2::element_text(colour = "black"),
    axis.text = ggplot2::element_text(colour = "black"),
    panel.grid.major.x = ggplot2::element_blank(),
    panel.grid.minor = ggplot2::element_blank(),
    plot.caption = ggplot2::element_text(hjust = 0),
    plot.caption.position = "plot"
  )

ggplot2::ggsave(out_png, p, width = 8, height = 5, dpi = 300, bg = "white")

# ---------------------------------------------------------------------------- #
# Save
old <- options(width = 150)
writeLines(utils::capture.output({
  cat("PATIENTS BY WORST TREATMENT-EMERGENT ADVERSE EVENT SEVERITY\n")
  cat("\n==== 1. SUBJECTS IN ADAE WHO ARE NOT IN THE SAFETY POPULATION ====\n")
  cat("Subjects: ", length(not_in_pop), "\n", sep = "")
  if (length(not_in_pop) > 0) cat(not_in_pop, sep = "\n")
  cat("\n==== 2. PATIENTS PER ARM AND GROUP ====\n")
  print(
    counts |>
      dplyr::mutate(pct = sprintf("%.2f", pct)) |>
      dplyr::select(ACTARM, GROUP, n, N, pct, label),
    row.names = FALSE, right = FALSE
  )
  cat("\n==== 3. CHECKS ====\n")
  cat(checks, sep = "\n")
}), out_txt)
options(old)
