# ---------------------------------------------------------------------------- #
# Question 2 | ADaM ADSL with {admiral}
#
# Purpose: derive a subject-level analysis dataset (one row per subject),
#   following the structure of the admiral ADSL vignette.
#
# Inputs (packaged data, independent of the Question 1 output):
#   - pharmaversesdtm::dm: demographics, the basis of ADSL
#   - pharmaversesdtm::ex: exposure (TRTSDTM, TRTEDTM)
#   - pharmaversesdtm::vs, ae, ds: vital signs, adverse events, disposition
#     (LSTAVLDT)
#
# Outputs (in question_2_adam/):
#   - adsl.rds: ADSL with date and datetime classes kept
#   - adsl.csv: ADSL as text; datetimes written as ISO 8601
#
# Derivations (all DM variables are kept):
#   - AGEGR9 / AGEGR9N: DM.AGE grouped as "<18" = 1, "18 - 50" = 2,
#     ">50" = 3; age 50 belongs to "18 - 50".
#   - TRTSDTM / TRTSTMF: datetime of the first valid-dose exposure
#     (EX.EXSTDTC) with a complete date. Missing time imputed with 00;
#     flag not set when only seconds are missing.
#   - TRTEDTM / TRTETMF: datetime of the last valid-dose exposure
#     (EX.EXENDTC), as in the vignette; missing time imputed as 23:59:59.
#     Needed for LSTAVLDT.
#     Valid dose: EXDOSE > 0, or EXDOSE == 0 for placebo.
#   - ITTFL: "Y" if DM.ARM is populated, otherwise "N" (as specified; this
#     includes screen failures, see the ITTFL section).
#   - LSTAVLDT: last known alive date, the latest of: complete VS date with
#     a result, complete AE start date, complete DS start date and the date
#     part of TRTEDTM. Complete dates only; no imputation.

# ---------------------------------------------------------------------------- #
# Inputs
# SDTM blanks ("") are converted to NA so that missing values are handled
# in one way throughout.
dm <- admiral::convert_blanks_to_na(pharmaversesdtm::dm)
ex <- admiral::convert_blanks_to_na(pharmaversesdtm::ex)
vs <- admiral::convert_blanks_to_na(pharmaversesdtm::vs)
ae <- admiral::convert_blanks_to_na(pharmaversesdtm::ae)
ds <- admiral::convert_blanks_to_na(pharmaversesdtm::ds)

adsl <- dm

# Check: one row per subject in DM
c(rows = nrow(adsl), subjects = dplyr::n_distinct(adsl$USUBJID))

# ---------------------------------------------------------------------------- #
# AGEGR9 and AGEGR9N
# Age group from DM.AGE; subjects with missing AGE stay missing.
agegr9_def <- admiral::exprs(
  ~condition,                ~AGEGR9,   ~AGEGR9N,
  AGE < 18,                  "<18",     1,
  AGE >= 18 & AGE <= 50,     "18 - 50", 2,
  AGE > 50,                  ">50",     3
)

adsl <- adsl |>
  admiral::derive_vars_cat(definition = agegr9_def)

# Check: groups and codes
dplyr::count(adsl, AGEGR9N, AGEGR9)

# ---------------------------------------------------------------------------- #
# TRTSDTM / TRTSTMF and TRTEDTM / TRTETMF
# TRTSDTM/TRTSTMF follow the detailed specification. Only exposure records
# with a valid dose (EXDOSE > 0, or EXDOSE = 0 and EXTRT contains
# "PLACEBO") and a complete date part are used. A completely missing time
# is imputed as 00:00:00, a partly missing time with 00 for the missing
# parts; TRTSTMF stays blank if only seconds are missing.
# In this data every EXSTDTC is date-only, so all 254 dosed subjects have
# TRTSTMF = "H". TRTSDTM, TRTEDTM and their flags match
# pharmaverseadam::adsl exactly (see compare_with_reference.R).
# Implementation: highest_imputation = "h" imputes time only, so records
# with an incomplete date stay missing and are excluded; start times use
# time_imputation = "first", end times (EXENDTC) "last" (23:59:59), as in
# the vignette; ignore_seconds_flag = TRUE leaves the flag blank when only
# seconds are missing.
ex_ext <- ex |>
  admiral::derive_vars_dtm(
    dtc = EXSTDTC,
    new_vars_prefix = "EXST",
    highest_imputation = "h",
    time_imputation = "first",
    ignore_seconds_flag = TRUE
  ) |>
  admiral::derive_vars_dtm(
    dtc = EXENDTC,
    new_vars_prefix = "EXEN",
    highest_imputation = "h",
    time_imputation = "last",
    ignore_seconds_flag = TRUE
  )

# First and last valid-dose record per subject, in date/time order
adsl <- adsl |>
  admiral::derive_vars_merged(
    dataset_add = ex_ext,
    by_vars = admiral::exprs(STUDYID, USUBJID),
    filter_add = (EXDOSE > 0 |
      (EXDOSE == 0 & stringr::str_detect(EXTRT, "PLACEBO"))) &
      !is.na(EXSTDTM),
    new_vars = admiral::exprs(TRTSDTM = EXSTDTM, TRTSTMF = EXSTTMF),
    order = admiral::exprs(EXSTDTM, EXSEQ),
    mode = "first"
  ) |>
  admiral::derive_vars_merged(
    dataset_add = ex_ext,
    by_vars = admiral::exprs(STUDYID, USUBJID),
    filter_add = (EXDOSE > 0 |
      (EXDOSE == 0 & stringr::str_detect(EXTRT, "PLACEBO"))) &
      !is.na(EXENDTM),
    new_vars = admiral::exprs(TRTEDTM = EXENDTM, TRTETMF = EXENTMF),
    order = admiral::exprs(EXENDTM, EXSEQ),
    mode = "last"
  )

# Check: imputation flags (NA expected for subjects never dosed)
dplyr::count(adsl, TRTSTMF, TRTETMF)

# ---------------------------------------------------------------------------- #
# ITTFL
# Follows the rule as written: "Y" if DM.ARM is not missing, otherwise "N".
# Screen failures have ARM = "Screen Failure" rather than a missing value,
# so all 306 subjects are flagged. If ITT is intended as randomised
# subjects only, excluding the 52 screen failures would give 254.
# Blanks were converted to NA above, so a single is.na() test covers both
# NA and "".
adsl <- adsl |>
  dplyr::mutate(ITTFL = dplyr::if_else(!is.na(ARM), "Y", "N"))

# Check: flag against arm
dplyr::count(adsl, ITTFL, ARM)

# ---------------------------------------------------------------------------- #
# LSTAVLDT
# Last known alive date: the latest of four sources (see header). Source
# dates are converted without imputation, so partial dates become NA and
# are not used. TRTEDT (date part of TRTEDTM) is a temporary helper.
vs_ext <- vs |>
  admiral::derive_vars_dt(dtc = VSDTC, new_vars_prefix = "VS")
ae_ext <- ae |>
  admiral::derive_vars_dt(dtc = AESTDTC, new_vars_prefix = "AEST")
ds_ext <- ds |>
  admiral::derive_vars_dt(dtc = DSSTDTC, new_vars_prefix = "DSST")

adsl <- adsl |>
  admiral::derive_vars_dtm_to_dt(source_vars = admiral::exprs(TRTEDTM))

adsl <- adsl |>
  admiral::derive_vars_extreme_event(
    by_vars = admiral::exprs(STUDYID, USUBJID),
    events = list(
      admiral::event(
        dataset_name = "vs",
        order = admiral::exprs(VSDT, VSSEQ),
        condition = !is.na(VSDT) & !(is.na(VSSTRESN) & is.na(VSSTRESC)),
        set_values_to = admiral::exprs(LSTAVLDT = VSDT, seq = VSSEQ)
      ),
      admiral::event(
        dataset_name = "ae",
        order = admiral::exprs(AESTDT, AESEQ),
        condition = !is.na(AESTDT),
        set_values_to = admiral::exprs(LSTAVLDT = AESTDT, seq = AESEQ)
      ),
      admiral::event(
        dataset_name = "ds",
        order = admiral::exprs(DSSTDT, DSSEQ),
        condition = !is.na(DSSTDT),
        set_values_to = admiral::exprs(LSTAVLDT = DSSTDT, seq = DSSEQ)
      ),
      admiral::event(
        dataset_name = "adsl",
        condition = !is.na(TRTEDT),
        set_values_to = admiral::exprs(LSTAVLDT = TRTEDT, seq = 0)
      )
    ),
    source_datasets = list(vs = vs_ext, ae = ae_ext, ds = ds_ext, adsl = adsl),
    tmp_event_nr_var = event_nr,
    order = admiral::exprs(LSTAVLDT, seq, event_nr),
    mode = "last",
    new_vars = admiral::exprs(LSTAVLDT)
  )

# Check: LSTAVLDT is never before the last treatment date (expected 0)
sum(adsl$LSTAVLDT < adsl$TRTEDT, na.rm = TRUE)

# ---------------------------------------------------------------------------- #
# Final dataset
# DM variables plus the derived variables; the TRTEDT helper is dropped.
# The CSV gets ISO 8601 text for datetimes so that midnight times are not
# lost; the RDS keeps the original classes.
adsl <- adsl |>
  dplyr::select(
    dplyr::all_of(names(dm)),
    AGEGR9, AGEGR9N, TRTSDTM, TRTSTMF, TRTEDTM, TRTETMF, ITTFL, LSTAVLDT
  )

saveRDS(adsl, "question_2_adam/adsl.rds")

adsl |>
  dplyr::mutate(dplyr::across(
    dplyr::where(lubridate::is.POSIXct),
    \(x) format(x, "%Y-%m-%dT%H:%M:%S")
  )) |>
  utils::write.csv("question_2_adam/adsl.csv", row.names = FALSE, na = "")

# Checks: structure, groups, flags and missing values
c(
  rows = nrow(adsl),
  dm_rows = nrow(pharmaversesdtm::dm),
  subjects = dplyr::n_distinct(adsl$USUBJID)
)
dplyr::count(adsl, AGEGR9N, AGEGR9)
dplyr::count(adsl, ITTFL)
dplyr::count(adsl, TRTSTMF)
c(
  missing_TRTSDTM = sum(is.na(adsl$TRTSDTM)),
  missing_LSTAVLDT = sum(is.na(adsl$LSTAVLDT))
)
utils::sessionInfo()
