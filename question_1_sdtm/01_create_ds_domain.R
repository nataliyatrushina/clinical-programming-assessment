# Question 1 | Planned SDTM disposition derivations
# DSTERM: verbatim term as collected (reason for disposition events; milestone
#   name for protocol milestones).
# DSDECOD: DSTERM mapped to controlled terminology (study_ct, codelist C66727
#   for disposition events), so that equivalent outcomes are grouped consistently.
# DSSTDY: derived from DSSTDTC relative to DM.RFSTDTC (day 1). The preceding
#   date is day -1, as SDTM has no study day 0. Left missing if either date
#   is incomplete.
# DSSEQ: assigned within USUBJID after sorting by DSSTDTC and DSTERM, so that
#   numbering is reproducible.

study_ct <- read.csv("sdtm_ct.csv", na.strings = c("", "NA")) |>
  dplyr::filter(codelist_code %in% c("C66727", "VISIT", "VISITNUM"))

ds_raw <- pharmaverseraw::ds_raw
dm <- pharmaversesdtm::dm

# Add oak_id, raw_source and patient_number so that every derived value
# can be traced back to its raw record
ds_raw <- sdtm.oak::generate_oak_id_vars(
  raw_dat = ds_raw,
  pat_var = "PATNUM",
  raw_src = "ds_raw"
)

head(dplyr::select(ds_raw, oak_id, raw_source, patient_number, PATNUM), 3)

# DSTERM: start from the collected term (IT.DSTERM).
# Records where OTHERSP is populated are overwritten in a later step.
ds <- sdtm.oak::assign_no_ct(
  raw_dat = ds_raw,
  raw_var = "IT.DSTERM",
  tgt_var = "DSTERM",
  id_vars = sdtm.oak::oak_id_vars()
)

head(ds, 3)

# DSDECOD: map IT.DSDECOD through codelist C66727 (completion/discontinuation
# reason). Records where OTHERSP is populated are overwritten in a later step.
ds <- ds |>
  sdtm.oak::assign_ct(
    raw_dat = ds_raw,
    raw_var = "IT.DSDECOD",
    tgt_var = "DSDECOD",
    ct_spec = study_ct,
    ct_clst = "C66727",
    id_vars = sdtm.oak::oak_id_vars()
  )

dplyr::count(ds, DSDECOD)

# Every DSDECOD (except OTHERSP records, still NA here) must be a valid term
valid_terms <- c(study_ct$term_value[study_ct$codelist_code == "C66727"], "RANDOMIZED")
bad <- setdiff(stats::na.omit(unique(ds$DSDECOD)), valid_terms)
if (length(bad) > 0) stop("Invalid DSDECOD values: ", paste(bad, collapse = ", "))


visit_ct <- study_ct$collected_value[study_ct$codelist_code == "VISIT"]
setdiff(unique(ds_raw$INSTANCE), visit_ct)
# VISIT and VISITNUM: both derived from the raw visit name (INSTANCE),
# using the study-specific VISIT and VISITNUM codelists in study_ct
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

dplyr::count(ds, VISITNUM, VISIT)


# Unscheduled and ad hoc visits are not in the VISITNUM codelist.
# Numbering follows the study convention, verified against pharmaversesdtm::ds:
# "UNSCHEDULED x.y" -> x.y; "AMBUL ECG REMOVAL" -> 6
ds <- ds |>
  dplyr::mutate(
    VISITNUM = dplyr::case_when(
      grepl("^UNSCHEDULED ", VISIT) ~ as.numeric(sub("^UNSCHEDULED ", "", VISIT)),
      VISIT == "AMBUL ECG REMOVAL"  ~ 6,
      .default = suppressWarnings(as.numeric(VISITNUM))
    )
  )

class(ds$VISITNUM)
sum(is.na(ds$VISITNUM))
dplyr::count(ds, VISITNUM, VISIT)


head(ds_raw[c("IT.DSSTDAT", "DSDTCOL", "DSTMCOL")], 5)
sum(is.na(ds_raw$IT.DSSTDAT))
sum(is.na(ds_raw$DSTMCOL))

# DSSTDTC: event start date, collected as MM-DD-YYYY -> ISO 8601 (YYYY-MM-DD)
# DSDTC: collection date + time (hh:mm), -> ISO 8601 (YYYY-MM-DDThh:mm);
#   date only when time was not collected
ds <- ds |>
  sdtm.oak::assign_datetime(
    raw_dat = ds_raw,
    raw_var = "IT.DSSTDAT",
    tgt_var = "DSSTDTC",
    raw_fmt = "m-d-y",
    id_vars = sdtm.oak::oak_id_vars()
  ) |>
  sdtm.oak::assign_datetime(
    raw_dat = ds_raw,
    raw_var = c("DSDTCOL", "DSTMCOL"),
    tgt_var = "DSDTC",
    raw_fmt = c("m-d-y", "H:M"),
    id_vars = sdtm.oak::oak_id_vars()
  )

head(ds[c("patient_number", "DSSTDTC", "DSDTC")], 5)





ds <- ds |>
  dplyr::mutate(DSTERM = dplyr::coalesce(OTHERSP, IT.DSTERM))
