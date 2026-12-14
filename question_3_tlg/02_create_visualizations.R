# ---------------------------------------------------------------------------- #
# Question 3 | Adverse event figures
#
# Purpose: two {ggplot2} figures describing adverse events.
#
# Inputs:
#   - pharmaverseadam::adae: adverse events (ACTARM, AESEV, AETERM)
#
# Outputs:
#   - question_3_tlg/ae_severity_by_treatment.png
#   - question_3_tlg/ae_top10_incidence.png
#
# Rules:
#   - Both figures use all ADAE records. For plot 1, this reproduces the
#     sample bar totals (about 300 / 435 / 455); restricting to
#     treatment-emergent AEs would give 281 / 414 / 427.
#   - Plot 1 counts events, stacked by severity within actual arm.
#   - Plot 2 counts subjects per term (incidence) with 95% Clopper-Pearson
#     confidence intervals from stats::binom.test().

# ---------------------------------------------------------------------------- #
# Inputs
adae <- pharmaverseadam::adae

# Check: records and subjects
c(records = nrow(adae), subjects = dplyr::n_distinct(adae$USUBJID))

# ---------------------------------------------------------------------------- #
# Plot 1: AE severity by treatment
# Event counts per actual arm, stacked by severity (mild at the bottom).
sev <- adae |>
  dplyr::mutate(
    AESEV = factor(AESEV, levels = c("SEVERE", "MODERATE", "MILD"))
  )

p_sev <- ggplot2::ggplot(sev, ggplot2::aes(x = ACTARM, fill = AESEV)) +
  ggplot2::geom_bar() +
  ggplot2::labs(
    title = "AE severity distribution by treatment",
    x = "Treatment Arm",
    y = "Count of AEs",
    fill = "Severity/Intensity"
  ) +
  ggplot2::theme_minimal()

ggplot2::ggsave(
  "question_3_tlg/ae_severity_by_treatment.png", p_sev,
  width = 8, height = 5, dpi = 300, bg = "white"
)

# Check: bar totals per arm
dplyr::count(adae, ACTARM)

# ---------------------------------------------------------------------------- #
# Plot 1 (v2): AE severity by treatment, alternative presentation
# Alternative presentation; same data as Plot 1. Narrower bars, black text,
# an ordinal blue palette (mild light, severe dark; mild still at the
# bottom), thin white gaps between segments, the total per arm above each
# bar, no vertical gridlines and a y-axis that starts at 0.
sev_cols <- c(MILD = "#84b9f3", MODERATE = "#2370cd", SEVERE = "#0e3d7e")
sev_totals <- dplyr::count(adae, ACTARM, name = "n_ae")

p_sev_v2 <- ggplot2::ggplot(sev, ggplot2::aes(x = ACTARM, fill = AESEV)) +
  ggplot2::geom_bar(width = 0.5, colour = "white", linewidth = 0.4) +
  ggplot2::geom_text(
    data = sev_totals,
    ggplot2::aes(x = ACTARM, y = n_ae, label = n_ae),
    inherit.aes = FALSE,
    vjust = -0.5,
    colour = "black"
  ) +
  ggplot2::scale_fill_manual(values = sev_cols) +
  ggplot2::scale_y_continuous(
    expand = ggplot2::expansion(mult = c(0, 0.05))
  ) +
  ggplot2::labs(
    title = "AE severity distribution by treatment",
    x = "Treatment Arm",
    y = "Count of AEs",
    fill = "Severity/Intensity"
  ) +
  ggplot2::theme_minimal() +
  ggplot2::theme(
    text = ggplot2::element_text(colour = "black"),
    axis.text = ggplot2::element_text(colour = "black"),
    panel.grid.major.x = ggplot2::element_blank(),
    panel.grid.minor = ggplot2::element_blank()
  )

ggplot2::ggsave(
  "question_3_tlg/ae_severity_by_treatment_v2.png", p_sev_v2,
  width = 8, height = 5, dpi = 300, bg = "white"
)

# Check: totals shown above the bars (same as Plot 1)
sev_totals

# ---------------------------------------------------------------------------- #
# Plot 2: top 10 AEs by subject incidence with 95% CIs
# Denominator: subjects with at least one record in ADAE (n = 225), as in
# the sample output. The ADSL safety population (254 treated subjects)
# would be the alternative, giving lower percentages.
n_subj <- dplyr::n_distinct(adae$USUBJID)

top10 <- adae |>
  dplyr::distinct(USUBJID, AETERM) |>
  dplyr::count(AETERM, name = "n_ae") |>
  dplyr::slice_max(n_ae, n = 10, with_ties = FALSE) |>
  dplyr::rowwise() |>
  dplyr::mutate(
    ci = list(stats::binom.test(n_ae, n_subj)$conf.int),
    pct = 100 * n_ae / n_subj,
    lower = 100 * ci[[1]],
    upper = 100 * ci[[2]]
  ) |>
  dplyr::ungroup() |>
  dplyr::select(-ci) |>
  dplyr::mutate(AETERM = stats::reorder(AETERM, pct))

p_top <- ggplot2::ggplot(top10, ggplot2::aes(x = pct, y = AETERM)) +
  ggplot2::geom_errorbar(
    ggplot2::aes(xmin = lower, xmax = upper),
    width = 0.2
  ) +
  ggplot2::geom_point(size = 2.5) +
  ggplot2::labs(
    title = "Top 10 Most Frequent Adverse Events",
    subtitle = sprintf(
      "n = %d subjects with at least one AE; 95%% Clopper-Pearson CIs",
      n_subj
    ),
    x = "Percentage of Patients (%)",
    y = NULL
  ) +
  ggplot2::theme_minimal()

ggplot2::ggsave(
  "question_3_tlg/ae_top10_incidence.png", p_top,
  width = 8, height = 5, dpi = 300, bg = "white"
)

# Check: top 10 terms with incidence and CI
top10 |>
  dplyr::arrange(dplyr::desc(pct)) |>
  dplyr::mutate(dplyr::across(c(pct, lower, upper), \(x) round(x, 1)))

utils::sessionInfo()
