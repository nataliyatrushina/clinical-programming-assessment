# ---------------------------------------------------------------------------- #
# Question 1 | SDTM DS (disposition) domain with {sdtm.oak} 0.2.0
#
# Purpose: derive the SDTM DS domain from the raw disposition data.
#
# Inputs:
#   - sdtm_ct.csv: study controlled terminology (codelists C66727, VISIT and
#     VISITNUM). Read relative to the working directory (the project root).
#   - pharmaverseraw::ds_raw: raw disposition data
#   - pharmaversesdtm::dm: SDTM demographics (RFSTDTC, for DSSTDY)
#
# Outputs:
#   - ds: DS data frame in memory (not yet written to file)
#
# Mapping rules:
#   - DSTERM: verbatim term as collected (reason for disposition events;
#     milestone name for protocol milestones).
#   - DSDECOD: DSTERM mapped to controlled terminology (study_ct, codelist
#     C66727 for disposition events), so that equivalent outcomes are grouped
#     consistently.
#   - VISIT, VISITNUM: raw visit name (INSTANCE) mapped through the study
#     VISIT and VISITNUM codelists; unscheduled and ad hoc visits numbered
#     by study convention.
#   - DSSTDTC: event start date as ISO 8601 (YYYY-MM-DD).
#   - DSDTC: collection date and time as ISO 8601 (YYYY-MM-DDThh:mm).
#   - DSSTDY (planned): derived from DSSTDTC relative to DM.RFSTDTC (day 1).
#     The preceding date is day -1, as SDTM has no study day 0. Left missing
#     if either date is incomplete.
#   - DSSEQ (planned): assigned within USUBJID after sorting by DSSTDTC and
#     DSTERM, so that numbering is reproducible.
#   - OTHERSP records: DSTERM and DSDECOD take the OTHERSP value.
#   - DSCAT: "OTHER EVENT" if OTHERSP is populated; otherwise
#     "PROTOCOL MILESTONE" for randomisation, else "DISPOSITION EVENT".

# ---------------------------------------------------------------------------- #
# Inputs
# Study CT restricted to the codelists used below; raw DS and SDTM DM.
study_ct <- utils::read.csv("sdtm_ct.csv", na.strings = c("", "NA")) |>
  dplyr::filter(codelist_code %in% c("C66727", "VISIT", "VISITNUM"))

ds_raw <- pharmaverseraw::ds_raw
dm <- pharmaversesdtm::dm

# ---------------------------------------------------------------------------- #
# oak ID variables
# Add oak_id, raw_source and patient_number (from PATNUM) so that every
# derived value can be traced back to its raw record.
ds_raw <- sdtm.oak::generate_oak_id_vars(
  raw_dat = ds_raw,
  pat_var = "PATNUM",
  raw_src = "ds_raw"
)

# Check: ID variables alongside the raw patient number
utils::head(dplyr::select(ds_raw, oak_id, raw_source, patient_number, PATNUM), 3)

# ---------------------------------------------------------------------------- #
# DSTERM
# Taken as collected from IT.DSTERM, without controlled terminology.
# Records where OTHERSP is populated are overwritten in a later section.
ds <- sdtm.oak::assign_no_ct(
  raw_dat = ds_raw,
  raw_var = "IT.DSTERM",
  tgt_var = "DSTERM",
  id_vars = sdtm.oak::oak_id_vars()
)

# Check: first records
utils::head(ds, 3)

# ---------------------------------------------------------------------------- #
# DSDECOD
# IT.DSDECOD mapped through codelist C66727 (completion/discontinuation
# reason). Records where OTHERSP is populated are overwritten in a later
# section.
ds <- ds |>
  sdtm.oak::assign_ct(
    raw_dat = ds_raw,
    raw_var = "IT.DSDECOD",
    tgt_var = "DSDECOD",
    ct_spec = study_ct,
    ct_clst = "C66727",
    id_vars = sdtm.oak::oak_id_vars()
  )

# Every DSDECOD (except OTHERSP records, still NA here) must be a valid term
valid_terms <- c(
  study_ct$term_value[study_ct$codelist_code == "C66727"],
  "RANDOMIZED"
)
bad <- setdiff(stats::na.omit(unique(ds$DSDECOD)), valid_terms)
if (length(bad) > 0) {
  stop("Invalid DSDECOD values: ", paste(bad, collapse = ", "))
}

# Check: distribution of DSDECOD
dplyr::count(ds, DSDECOD)

# ---------------------------------------------------------------------------- #
# VISIT and VISITNUM
# Both derived from the raw visit name (INSTANCE), using the study-specific
# VISIT and VISITNUM codelists in study_ct.
# Unscheduled and ad hoc visits are not in the VISITNUM codelist. Numbering
# follows the study convention, verified against pharmaversesdtm::ds:
# "UNSCHEDULED x.y" -> x.y; "AMBUL ECG REMOVAL" -> 6.
ds <- ds |>
  sdtm.oak::assign_ct(
    raw_dat = ds_raw,
    raw_var = "INSTANCE",
    tgt_var = "VISIT",
    ct_spec = study_ct,
    ct_clst = "VISIT",
    id_vars = sdtm.oak::oak_id_vars()
  ) |>
  sdtm.oak::assign_ct(
    raw_dat = ds_raw,
    raw_var = "INSTANCE",
    tgt_var = "VISITNUM",
    ct_spec = study_ct,
    ct_clst = "VISITNUM",
    id_vars = sdtm.oak::oak_id_vars()
  )

ds <- ds |>
  dplyr::mutate(
    VISITNUM = dplyr::case_when(
      grepl("^UNSCHEDULED ", VISIT) ~ sub("^UNSCHEDULED ", "", VISIT),
      VISIT == "AMBUL ECG REMOVAL" ~ "6",
      .default = VISITNUM
    ),
    VISITNUM = as.numeric(VISITNUM)
  )

# Check: every VISIT has a numeric VISITNUM (no NA rows expected)
dplyr::count(ds, VISITNUM, VISIT)

# ---------------------------------------------------------------------------- #
# DSSTDTC
# Event start date, collected in IT.DSSTDAT as MM-DD-YYYY, converted to
# ISO 8601 (YYYY-MM-DD).
ds <- ds |>
  sdtm.oak::assign_datetime(
    raw_dat = ds_raw,
    raw_var = "IT.DSSTDAT",
    tgt_var = "DSSTDTC",
    raw_fmt = "m-d-y",
    id_vars = sdtm.oak::oak_id_vars()
  )

# Check: first converted dates
utils::head(ds[c("patient_number", "DSSTDTC")], 5)

# ---------------------------------------------------------------------------- #
# DSDTC
# Collection date (DSDTCOL, MM-DD-YYYY) and time (DSTMCOL, hh:mm) combined
# as ISO 8601 (YYYY-MM-DDThh:mm); date only when time was not collected.
ds <- ds |>
  sdtm.oak::assign_datetime(
    raw_dat = ds_raw,
    raw_var = c("DSDTCOL", "DSTMCOL"),
    tgt_var = "DSDTC",
    raw_fmt = c("m-d-y", "H:M"),
    id_vars = sdtm.oak::oak_id_vars()
  )

# Check: first converted date-times
utils::head(ds[c("patient_number", "DSDTC")], 5)

# ---------------------------------------------------------------------------- #
# OTHERSP overrides and DSCAT
# eCRF rules: if OTHERSP is populated, DSTERM takes the OTHERSP value as
# collected, DSDECOD takes it in upper case (standardised term, consistent
# with pharmaversesdtm::ds), and DSCAT = "OTHER EVENT". Otherwise
# DSCAT = "PROTOCOL MILESTONE" when IT.DSDECOD is "Randomized", else
# "DISPOSITION EVENT".
# OTHERSP and IT.DSDECOD are joined temporarily from ds_raw by the oak IDs.
ds <- ds |>
  dplyr::left_join(
    dplyr::select(
      ds_raw,
      dplyr::all_of(sdtm.oak::oak_id_vars()), OTHERSP, IT.DSDECOD
    ),
    by = sdtm.oak::oak_id_vars()
  ) |>
  dplyr::mutate(
    DSTERM = dplyr::if_else(!is.na(OTHERSP), OTHERSP, DSTERM),
    DSDECOD = dplyr::if_else(!is.na(OTHERSP), toupper(OTHERSP), DSDECOD),
    DSCAT = dplyr::case_when(
      !is.na(OTHERSP) ~ "OTHER EVENT",
      IT.DSDECOD == "Randomized" ~ "PROTOCOL MILESTONE",
      .default = "DISPOSITION EVENT"
    )
  ) |>
  dplyr::select(-OTHERSP, -IT.DSDECOD)

# Check: no missing terms remain; categories as expected
colSums(is.na(ds[c("DSTERM", "DSDECOD", "DSCAT")]))
dplyr::count(ds, DSCAT, DSDECOD)

# ---------------------------------------------------------------------------- #
# Checks so far
# One record per raw record is expected; missing values per derived variable
# should match the gaps in the corresponding raw variables.
nrow(ds) == nrow(ds_raw)
colSums(is.na(ds[c("DSTERM", "DSDECOD", "DSCAT", "VISIT", "VISITNUM", "DSSTDTC", "DSDTC")]))
