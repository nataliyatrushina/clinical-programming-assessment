# ---------------------------------------------------------------------------- #
# Question 3 | Adverse event severity plot (Plot 1), version 3
#
# Purpose: updated version 2 of Plot 1 from 02_create_visualizations.R, with
#   segment labels and the number of subjects per arm. The original Plot 1
#   and version 2 are unchanged.
#
# Inputs:
#   - pharmaverseadam::adae: adverse events (ACTARM, AESEV)
#   - pharmaverseadam::adsl: safety population (ACTARM, SAFFL)
#
# Outputs:
#   - question_3_tlg/ae_severity_by_treatment_v3.png
#
# Rules:
#   - All ADAE records are counted, as in the original Plot 1.
#   - Percentages: records of each severity / all records in the arm.
#     Labels are rounded to whole numbers, so the printed values of a bar can
#     add up to 99% or 101%; the unrounded values add up to 100%.
#   - N: subjects per actual arm with SAFFL == "Y" in ADSL.
#   - Arms are shown in order of increasing dose.

# ---------------------------------------------------------------------------- #
# Inputs
# Arms in order of increasing dose
arms <- c("Placebo", "Xanomeline Low Dose", "Xanomeline High Dose")

adae <- pharmaverseadam::adae |>
  dplyr::mutate(ACTARM = factor(ACTARM, levels = arms))
adsl <- pharmaverseadam::adsl |>
  dplyr::filter(SAFFL == "Y") |>
  dplyr::mutate(ACTARM = factor(ACTARM, levels = arms))

# Check: every record belongs to one of the three arms
stopifnot(!anyNA(adae$ACTARM), !anyNA(adsl$ACTARM))

# ---------------------------------------------------------------------------- #
# Counts and labels
# Segments with fewer than min_inside records are too thin for a label, which
# is then placed beside the bar.
min_inside <- 20
bar_width <- 0.5

sev_counts <- adae |>
  dplyr::mutate(
    AESEV = factor(AESEV, levels = c("SEVERE", "MODERATE", "MILD"))
  ) |>
  dplyr::count(ACTARM, AESEV, name = "n_ae") |>
  # Stacking order, from the bottom: mild, moderate, severe
  dplyr::arrange(ACTARM, dplyr::desc(AESEV)) |>
  dplyr::mutate(
    pct = 100 * n_ae / sum(n_ae),
    y_mid = cumsum(n_ae) - n_ae / 2,
    label = sprintf("%d (%.0f%%)", n_ae, pct),
    .by = ACTARM
  )

sev_totals <- dplyr::count(adae, ACTARM, name = "n_ae")

# Tick labels: named vector (names are the arms in the data)
arm_n <- dplyr::count(adsl, ACTARM, name = "n_subj")

arm_labels <- stats::setNames(
  sprintf("%s\nN = %d", arm_n$ACTARM, arm_n$n_subj),
  as.character(arm_n$ACTARM)
)

# ---------------------------------------------------------------------------- #
# Checks (the script stops if one fails)
# Bar totals match the original Plot 1
expected_totals <- c(
  "Placebo" = 301L,
  "Xanomeline Low Dose" = 454L,
  "Xanomeline High Dose" = 436L
)
stopifnot(identical(
  stats::setNames(sev_totals$n_ae, as.character(sev_totals$ACTARM)),
  expected_totals
))

# Percentages add up to 100% in each bar, and segments add up to the total
pct_check <- sev_counts |>
  dplyr::summarise(
    n_ae = sum(n_ae),
    pct_sum = sum(pct),
    pct_sum_as_printed = sum(round(pct)),
    .by = ACTARM
  )
stopifnot(
  isTRUE(all.equal(pct_check$pct_sum, rep(100, nrow(pct_check)))),
  identical(pct_check$n_ae, sev_totals$n_ae)
)

# Every arm in the plot has a tick label, and no severity is missing
stopifnot(
  setequal(names(arm_labels), sev_totals$ACTARM),
  !anyNA(sev_counts$AESEV)
)

as.data.frame(sev_counts)
as.data.frame(pct_check)
as.data.frame(arm_n)

# ---------------------------------------------------------------------------- #
# Plot
sev_cols <- c(MILD = "#84b9f3", MODERATE = "#2370cd", SEVERE = "#0e3d7e")
# White text on dark segments, black text on light ones
text_cols <- c(MILD = "black", MODERATE = "white", SEVERE = "white")

labels_inside <- dplyr::filter(sev_counts, n_ae >= min_inside)
labels_beside <- dplyr::filter(sev_counts, n_ae < min_inside)

p_sev_v3 <- ggplot2::ggplot(sev_counts, ggplot2::aes(x = ACTARM, y = n_ae)) +
  ggplot2::geom_col(
    ggplot2::aes(fill = AESEV),
    width = bar_width, colour = "white", linewidth = 0.4
  ) +
  ggplot2::geom_text(
    data = labels_inside,
    ggplot2::aes(y = y_mid, label = label, colour = AESEV),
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
  ggplot2::geom_text(
    data = sev_totals,
    ggplot2::aes(label = n_ae),
    vjust = -0.5,
    colour = "black"
  ) +
  ggplot2::scale_fill_manual(values = sev_cols) +
  ggplot2::scale_colour_manual(values = text_cols) +
  ggplot2::scale_x_discrete(labels = arm_labels) +
  ggplot2::scale_y_continuous(
    expand = ggplot2::expansion(mult = c(0, 0.07))
  ) +
  ggplot2::labs(
    title = "Adverse event severity by treatment arm",
    subtitle = paste(
      "Number of adverse event records;",
      "percentages are within each arm"
    ),
    x = NULL,
    y = "Count of AEs",
    fill = "Severity/Intensity",
    caption = paste0(
      "All adverse event records in pharmaverseadam::adae ",
      "(not restricted to treatment-emergent events);\n",
      "a subject can contribute several records. ",
      "N = subjects in the safety population."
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

ggplot2::ggsave(
  "question_3_tlg/ae_severity_by_treatment_v3.png", p_sev_v3,
  width = 8, height = 5, dpi = 300, bg = "white"
)

utils::sessionInfo()
