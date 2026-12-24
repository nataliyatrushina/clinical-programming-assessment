# ---------------------------------------------------------------------------- #
# Validation | Last known alive date: source, difference and plausibility
#
# Inputs: question_2_adam/adsl.rds (LSTAVLDT), pharmaverseadam::adsl
#   (LSTALVDT), pharmaversesdtm (dm, ds, vs, ae, ex, lb, eg, sv, mh, pc)
# Outputs:
#   - validation/04_last_alive_date.txt: results, with one line per subject
#   - validation/lstavldt_difference.png: difference in days per subject
#
# Rules:
#   - The source of LSTAVLDT is every source whose latest complete date equals
#     LSTAVLDT. Several matching sources are labelled "Tied" and listed.
#   - Sources: disposition start, vital signs with a result, adverse event
#     start and the date part of TRTEDTM.
#   - Difference = LSTAVLDT minus LSTALVDT, in days.
#   - The date of death comes from DM.DTHDTC and, separately, from DS records
#     with DSDECOD = "DEATH".
#   - Sensitivity check: LSTAVLDT is recomputed without disposition records
#     with DSDECOD = "LOST TO FOLLOW-UP". The submitted ADSL is only read.
#
# Run from the repository root.

out_txt <- "validation/04_last_alive_date.txt"
out_png <- "validation/lstavldt_difference.png"

ours <- as.data.frame(readRDS("question_2_adam/adsl.rds"))
ref <- as.data.frame(pharmaverseadam::adsl)
dm <- as.data.frame(pharmaversesdtm::dm)
ds <- as.data.frame(pharmaversesdtm::ds)
vs <- as.data.frame(pharmaversesdtm::vs)

# Complete dates only; partial or blank values become NA
to_date <- function(dtc) {
  dtc <- substr(dtc, 1, 10)
  dtc[!grepl("^\\d{4}-\\d{2}-\\d{2}$", dtc)] <- NA
  as.Date(dtc)
}

# Latest complete date per subject, in the order of `ours`
latest <- function(data, var) {
  per_subject <- data.frame(
    USUBJID = data$USUBJID, DT = to_date(data[[var]])
  ) |>
    dplyr::filter(!is.na(DT)) |>
    dplyr::summarise(DT = max(DT), .by = USUBJID)
  per_subject$DT[match(ours$USUBJID, per_subject$USUBJID)]
}

# ---------------------------------------------------------------------------- #
# 1. Source of each date
has_result <- !is.na(vs$VSSTRESN) |
  !(is.na(vs$VSSTRESC) | vs$VSSTRESC == "")

sources <- list(
  "disposition" = latest(ds, "DSSTDTC"),
  "vital signs" = latest(vs[has_result, ], "VSDTC"),
  "adverse event start" = latest(pharmaversesdtm::ae, "AESTDTC"),
  "treatment end" = as.Date(ours$TRTEDTM)
)
is_source <- vapply(
  sources, \(x) !is.na(x) & x == ours$LSTAVLDT, logical(nrow(ours))
)

# Every date must be explained by a source, and no source may be later
stopifnot(
  !anyNA(ours$LSTAVLDT),
  rowSums(is_source) > 0,
  do.call(pmax, c(unname(sources), na.rm = TRUE)) == ours$LSTAVLDT
)

res <- data.frame(
  USUBJID = ours$USUBJID,
  ARM = ours$ARM,
  LSTAVLDT = ours$LSTAVLDT,
  LSTALVDT = ref$LSTALVDT[match(ours$USUBJID, ref$USUBJID)],
  SOURCE = apply(is_source, 1, \(x) {
    paste0(
      if (sum(x) > 1) "Tied: " else "Only: ",
      paste(names(sources)[x], collapse = " + ")
    )
  })
) |>
  dplyr::mutate(
    DIFF = as.integer(LSTAVLDT - LSTALVDT),
    RESULT = dplyr::case_when(
      is.na(LSTALVDT) ~ "No reference date",
      DIFF > 0 ~ "Later",
      DIFF < 0 ~ "Earlier",
      TRUE ~ "Equal"
    )
  )

source_counts <- res |>
  dplyr::summarise(
    Subjects = dplyr::n(),
    Equal = sum(RESULT == "Equal"),
    Later = sum(RESULT == "Later"),
    Earlier = sum(RESULT == "Earlier"),
    No_reference = sum(RESULT == "No reference date"),
    .by = SOURCE
  ) |>
  dplyr::arrange(dplyr::desc(Subjects))

no_ref <- dplyr::filter(res, is.na(LSTALVDT))
stopifnot(no_ref$ARM == "Screen Failure")

# ---------------------------------------------------------------------------- #
# 2. Plot
# Source colours are used only for subjects whose date differs from the
# reference. Subjects with the same date are light grey, and screen failures,
# which have no reference date, are a single darker grey in their own panel.
diff_sources <- c(
  "Only: disposition",
  "Tied: disposition + vital signs",
  "Tied: disposition + vital signs + treatment end",
  "Tied: disposition + vital signs + adverse event start + treatment end"
)
same <- "Same date as reference"
groups <- c(diff_sources, same)
cols <- stats::setNames(
  c("#f47230", "#257de0", "#00b894", "#191919", "grey75"), groups
)
shapes <- stats::setNames(c(16, 17, 15, 18, 16), groups)
sizes <- stats::setNames(c(2.6, 2.6, 2.6, 3.4, 1), groups)

# Subjects without a reference date have no difference. They are drawn at a
# placeholder position, labelled on the axis.
placeholder <- 1000
panels <- c(
  "Subjects with a reference date",
  "Screen failures: no reference date"
)
plot_data <- res |>
  dplyr::mutate(
    FACET = factor(ifelse(is.na(DIFF), panels[2], panels[1]), panels),
    Y = ifelse(is.na(DIFF), placeholder, DIFF),
    GROUP = factor(ifelse(RESULT == "Equal", same, SOURCE), groups)
  ) |>
  dplyr::arrange(FACET, Y, GROUP, USUBJID) |>
  dplyr::mutate(X = dplyr::row_number(), .by = FACET)
with_ref <- dplyr::filter(plot_data, !is.na(DIFF))
without_ref <- dplyr::filter(plot_data, is.na(DIFF))

# Every plotted source must have a colour
stopifnot(!anyNA(with_ref$GROUP))
group_labels <- paste0(
  groups, " (n = ", as.integer(table(with_ref$GROUP)[groups]), ")"
)

n_of <- function(x) sum(res$RESULT == x)
notes <- data.frame(
  FACET = factor(panels[c(1, 1, 2)], panels),
  X = c(1, 195, 1),
  Y = c(-40, 190, placeholder + 16),
  HJUST = c(0, 1, 0),
  LABEL = c(
    paste("Earlier than reference: n =", n_of("Earlier")),
    paste("Later than reference: n =", n_of("Later")),
    paste0(
      "n = ", n_of("No reference date"),
      "; the difference cannot be calculated"
    )
  )
)
# Sets the height of the lower panel
panel_range <- data.frame(
  FACET = factor(panels[2], panels), X = 1, Y = placeholder + c(-25, 25)
)
legend_title <- "Source of LSTAVLDT, where the date differs from the reference"

p_diff <- ggplot2::ggplot(with_ref, ggplot2::aes(x = X, y = Y)) +
  ggplot2::geom_hline(
    data = data.frame(FACET = factor(panels[1], panels), Y = 0),
    ggplot2::aes(yintercept = Y), colour = "grey90", linewidth = 0.4
  ) +
  ggplot2::geom_blank(data = panel_range) +
  ggplot2::geom_point(
    ggplot2::aes(colour = GROUP, shape = GROUP, size = GROUP)
  ) +
  ggplot2::geom_point(data = without_ref, colour = "grey50", size = 1.6) +
  ggplot2::geom_text(
    data = notes, ggplot2::aes(label = LABEL, hjust = HJUST),
    size = 3.4, colour = "black"
  ) +
  ggplot2::facet_grid(
    rows = ggplot2::vars(FACET), scales = "free_y", space = "free_y",
    labeller = ggplot2::label_wrap_gen(18)
  ) +
  ggplot2::scale_colour_manual(values = cols, labels = group_labels) +
  ggplot2::scale_shape_manual(values = shapes, labels = group_labels) +
  ggplot2::scale_size_manual(values = sizes, labels = group_labels) +
  ggplot2::scale_y_continuous(
    breaks = \(lim) if (lim[2] > 900) placeholder else seq(0, 250, 50),
    labels = \(x) ifelse(x == placeholder, "Not available", x)
  ) +
  ggplot2::labs(
    title = "Last known alive date: difference from the reference",
    subtitle = paste(
      "LSTAVLDT (this project) minus LSTALVDT (pharmaverseadam::adsl);",
      "one point per subject"
    ),
    x = "Subjects, ordered by difference within each panel",
    y = "Difference (days)",
    colour = legend_title,
    shape = legend_title,
    size = legend_title,
    caption = "Tied: several sources give the same latest date."
  ) +
  ggplot2::guides(colour = ggplot2::guide_legend(ncol = 1)) +
  ggplot2::theme_minimal() +
  ggplot2::theme(
    text = ggplot2::element_text(colour = "black"),
    axis.text = ggplot2::element_text(colour = "black"),
    strip.text.y = ggplot2::element_text(angle = 0, hjust = 0),
    legend.position = "top",
    legend.title.position = "top",
    legend.justification = "left",
    legend.key.height = ggplot2::unit(0.9, "lines"),
    plot.title.position = "plot",
    plot.caption.position = "plot",
    plot.caption = ggplot2::element_text(hjust = 0),
    panel.grid.major.x = ggplot2::element_blank(),
    panel.grid.minor = ggplot2::element_blank(),
    panel.spacing = ggplot2::unit(1, "lines")
  )

ggplot2::ggsave(
  out_png, p_diff, width = 9, height = 6.5, dpi = 300, bg = "white"
)

# ---------------------------------------------------------------------------- #
# 3. Death check
ds_death <- dplyr::filter(ds, DSDECOD == "DEATH")
stopifnot(!anyDuplicated(ds_death$USUBJID))

deaths <- data.frame(
  USUBJID = ours$USUBJID,
  LSTAVLDT = ours$LSTAVLDT,
  DM_DEATH = to_date(dm$DTHDTC[match(ours$USUBJID, dm$USUBJID)]),
  DS_DEATH = to_date(ds_death$DSSTDTC[match(ours$USUBJID, ds_death$USUBJID)])
) |>
  dplyr::filter(!is.na(DM_DEATH) | !is.na(DS_DEATH))

# A death with a partial or missing date would not be checked above
death_ids <- union(
  dm$USUBJID[dm$DTHFL %in% "Y" | !(is.na(dm$DTHDTC) | dm$DTHDTC == "")],
  ds_death$USUBJID
)
stopifnot(setequal(deaths$USUBJID, death_ids))

# ---------------------------------------------------------------------------- #
# 4. Subject lost to follow-up
id <- "01-703-1096"
date_vars <- list(
  c("ds", "DSSTDTC"), c("vs", "VSDTC"), c("ae", "AESTDTC"),
  c("ex", "EXSTDTC"), c("ex", "EXENDTC"), c("ae", "AEENDTC"),
  c("lb", "LBDTC"), c("eg", "EGDTC"), c("pc", "PCDTC"), c("mh", "MHDTC"),
  c("sv", "SVSTDTC")
)
subject_dates <- do.call(rbind, lapply(date_vars, \(v) {
  data <- as.data.frame(getExportedValue("pharmaversesdtm", v[1]))
  dates <- sort(unique(stats::na.omit(
    to_date(data[[v[2]]][data$USUBJID == id])
  )))
  data.frame(
    SOURCE = paste(toupper(v[1]), v[2], sep = "."),
    LATEST = if (length(dates)) format(max(dates)) else "none",
    DATES = if (length(dates)) paste(dates, collapse = ", ") else "none"
  )
}))
subject_ds <- ds |>
  dplyr::filter(USUBJID == id) |>
  dplyr::select(DSSTDTC, DSCAT, DSDECOD, DSTERM, VISIT)

row <- match(id, ours$USUBJID)
ds_date <- sources[["disposition"]][row]
other_dates <- do.call(c, lapply(unname(sources[-1]), \(x) x[row]))
last_other <- max(other_dates, na.rm = TRUE)
last_vs <- sources[["vital signs"]][row]

# ---------------------------------------------------------------------------- #
# 5. Sensitivity check: without loss to follow-up disposition records
is_ltfu <- ds$DSDECOD %in% "LOST TO FOLLOW-UP"
ltfu_subjects <- unique(ds$USUBJID[is_ltfu])

sources_sens <- sources
sources_sens[["disposition"]] <- latest(ds[!is_ltfu, ], "DSSTDTC")
sens_date <- do.call(pmax, c(unname(sources_sens), na.rm = TRUE))

# Every subject keeps a date, no date is later than the submitted one, and
# only subjects with a loss to follow-up record can change
sens_changed <- is.na(sens_date) | sens_date != ours$LSTAVLDT
stopifnot(
  !anyNA(sens_date),
  sens_date <= ours$LSTAVLDT,
  ours$USUBJID[sens_changed] %in% ltfu_subjects
)

sens <- data.frame(
  USUBJID = ours$USUBJID,
  LSTAVLDT = ours$LSTAVLDT,
  WITHOUT_LTFU = sens_date,
  DAYS_EARLIER = as.integer(ours$LSTAVLDT - sens_date),
  LSTALVDT = res$LSTALVDT
) |>
  dplyr::filter(USUBJID %in% ltfu_subjects)

# ---------------------------------------------------------------------------- #
# Save
old <- options(width = 150)
writeLines(utils::capture.output({
  cat("LAST KNOWN ALIVE DATE: LSTAVLDT (OURS) AND LSTALVDT (REFERENCE)\n")
  cat("\n==== 1. SOURCE OF LSTAVLDT ====\n")
  print(source_counts, row.names = FALSE, right = FALSE)
  cat("\n==== 2. DIFFERENCE IN DAYS ====\n")
  print(table(res$RESULT))
  cat("Subjects that differ: ", sum(res$RESULT != "Equal"), "\n", sep = "")
  cat("Range of the differences: ", min(res$DIFF, na.rm = TRUE), " to ",
      max(res$DIFF, na.rm = TRUE), " days\n", sep = "")
  cat("\n==== 3. DEATH CHECK ====\n")
  print(deaths, row.names = FALSE)
  cat("Subjects with a death record: ", nrow(deaths), "\n", sep = "")
  cat("DM and DS dates of death agree: ",
      sum(deaths$DM_DEATH == deaths$DS_DEATH, na.rm = TRUE), "\n", sep = "")
  cat("LSTAVLDT equal to the date of death: DM ",
      sum(deaths$LSTAVLDT == deaths$DM_DEATH, na.rm = TRUE), ", DS ",
      sum(deaths$LSTAVLDT == deaths$DS_DEATH, na.rm = TRUE), "\n", sep = "")
  cat("LSTAVLDT after the date of death: DM ",
      sum(deaths$LSTAVLDT > deaths$DM_DEATH, na.rm = TRUE), ", DS ",
      sum(deaths$LSTAVLDT > deaths$DS_DEATH, na.rm = TRUE), "\n", sep = "")
  cat("\n==== 4. SUBJECT ", id, " ====\n", sep = "")
  print(subject_dates, row.names = FALSE, right = FALSE)
  cat("\nDisposition records:\n")
  print(subject_ds, row.names = FALSE, right = FALSE)
  cat("\nLatest disposition date: ", format(ds_date), "\n", sep = "")
  cat("Latest other LSTAVLDT source date: ", format(last_other), " (",
      as.integer(ds_date - last_other), " days earlier)\n", sep = "")
  cat("Latest vital signs date: ", format(last_vs), " (",
      as.integer(ds_date - last_vs), " days earlier)\n", sep = "")
  cat("\n==== 5. SENSITIVITY: WITHOUT LOST TO FOLLOW-UP RECORDS ====\n")
  cat("Disposition records left out: ", sum(is_ltfu), " (",
      length(ltfu_subjects), " subjects)\n", sep = "")
  cat("Subjects whose date changes: ", sum(sens_changed), " of ",
      nrow(ours), "\n", sep = "")
  cat("\nSubjects with a loss to follow-up record:\n")
  print(sens, row.names = FALSE, right = FALSE)
  cat("\n==== ALL SUBJECTS ====\n")
  print(
    dplyr::select(res, USUBJID, LSTAVLDT, LSTALVDT, DIFF, SOURCE),
    row.names = FALSE, right = FALSE
  )
}), out_txt)
options(old)
