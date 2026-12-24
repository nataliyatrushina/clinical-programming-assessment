# Review against the pharmaverse reference datasets

Note: the references to the rules of SDTMIG and ADaMIG v1.3 in this document have been verified against the guides, except the rule on ARM before SDTMIG v3.3, which is supported by a secondary source; the status of each is listed in [point 5](open_questions.md#5-references-to-the-implementation-guides).

This review compares the submitted version with the pharmaverse reference datasets. In every comparison, BASE is the reference and COMPARE is the submitted dataset or table. The submitted code and outputs are unchanged. The points raised in the review and their status are listed in [open_questions.md](open_questions.md).

## Summary

| Comparison | Script | Output | Result |
| --- | --- | --- | --- |
| Input data | [00_check_inputs.R](00_check_inputs.R) | [00_check_inputs.txt](00_check_inputs.txt) | The datasets and references share the same source data |
| DS | [01_compare_ds.R](01_compare_ds.R) | [01_compare_ds.txt](01_compare_ds.txt) | All 850 records match; among the shared variables, only DSSEQ values differ |
| ADSL | [02_compare_adsl.R](02_compare_adsl.R) | [02_compare_adsl.txt](02_compare_adsl.txt) | All 306 subjects match; no values differ in the 31 shared variables; the last known alive date, named differently, differs for 115 subjects |
| Adverse-event table | [03_compare_ae_table.R](03_compare_ae_table.R) | [03_compare_ae_table.txt](03_compare_ae_table.txt) | All 1016 counts match |

Each difference is classified as a deliberate choice or as expected because of different inputs or specifications. No difference was classified as a likely error. Four differences that were uncertain at first (ADSL-1, ADSL-3, ADSL-4 and ADSL-8) are resolved against the specification.

### Scope

- The adverse-event check uses the same source dataset as the table. It is a check of counting logic, filters and denominators, not of the content of ADAE.
- The figures were not compared with a reference, but the worst-severity plot reproduces the table's counts of patients with any treatment-emergent event (65 for Placebo, 84 for Xanomeline Low Dose and 68 for Xanomeline High Dose).
- Variables without a counterpart in the reference were not checked against it.
- Plots on this branch show the treatment arms in order of increasing dose (Placebo, Xanomeline Low Dose, Xanomeline High Dose), while the submitted outputs on main use alphabetical order.

The comparisons were run with R 4.6.2 and the package versions recorded in `renv.lock`, including `diffdf` 1.1.2. To repeat them, run `renv::restore()` once and then the scripts from the repository root.

## Input data

- **DS:** the source is `pharmaverseraw::ds_raw`, documented in the package as "a raw dataset used to create pharmaversesdtm::ds". Both datasets have 850 records in the same order. Subject, term, decoded term, visit, start date and collection date agree in every row once converted.
- **ADSL:** both datasets start from `pharmaversesdtm::dm`. The 27 DM variables in the reference are identical to the source.
- **Adverse events:** the table and the independent counts both use `pharmaverseadam::adae`.

## DS

Records are matched by USUBJID and DSTERM. With USUBJID and DSSEQ, 274 records would be paired with a different event, because the two datasets number their records by different rules. The output contains both comparisons.

| No. | Difference | Classification |
| --- | --- | --- |
| DS-1 | DSSEQ differs for 274 records in 137 subjects | Deliberate choice |
| DS-2 | DSSPID is only in the reference | Expected because of different inputs or specifications |
| DS-3 | `ds.csv` has no variable labels | Expected because of different inputs or specifications |

**DS-1.** DSSEQ differs because records of a subject with the same DSSTDTC are sorted by DSTERM, while the reference keeps the raw record order. SDTMIG v3.4 describes --SEQ as a number that ensures the uniqueness of subject records within a domain and may be any valid number. DSSEQ is unique within subject in both datasets.

**DS-2.** DSSPID differs because `ds_raw` has no column for the 95 values populated in the reference. DSSPID is a permissible variable in SDTMIG v3.4.

**DS-3.** Labels are absent because the CSV format does not store them. A possible refinement is to save a second copy in a format that does.

No values differ in STUDYID, DOMAIN, USUBJID, DSTERM, DSDECOD, DSCAT, VISITNUM, VISIT, DSDTC, DSSTDTC or DSSTDY.

## ADSL

Records are matched by USUBJID. Of the 31 shared variables, 27 are copied from DM, so their agreement is expected. The other four are derived: TRTSDTM, TRTSTMF, TRTEDTM and TRTETMF. A separate check of these four, [compare_with_reference.R](../question_2_adam/compare_with_reference.R), also finds 0 differences across 306 subjects ([log](../question_2_adam/compare_with_reference.log)).

| No. | Difference | Classification |
| --- | --- | --- |
| ADSL-1 | The last known alive date is named LSTAVLDT; the reference uses LSTALVDT | Expected because of different inputs or specifications |
| ADSL-2 | The last known alive date differs for 115 subjects | Deliberate choice |
| ADSL-3 | For 14 of these subjects, the later date is supported only by a disposition date | Expected because of different inputs or specifications |
| ADSL-4 | Eight derived variables have no label | Expected because of different inputs or specifications |
| ADSL-5 | ITTFL is only in the submitted version and is "Y" for 52 screen failures | Deliberate choice |
| ADSL-6 | DOMAIN is only in the submitted version | Deliberate choice |
| ADSL-7 | AGEGR9 and AGEGR9N are only in the submitted version | Expected because of different inputs or specifications |
| ADSL-8 | 25 further variables are only in the reference, including TRT01P, TRT01A and SAFFL | Expected because of different inputs or specifications |

**ADSL-1.** The names differ in the order of two letters, so a comparison by name does not pair them. They were compared separately. LSTALVDT is also the name in the admiral ADSL template. Resolved: the specification uses the name LSTAVLDT.

**ADSL-2.** The dates differ because the two datasets use different sources:

- submitted version: latest of vital signs with a result, AE start, DS start and last treatment date;
- reference: latest of AE start, AE end, laboratory date and last treatment date.

Each rule was recalculated separately and reproduces its own dataset without a mismatch.

| Group | Subjects | Explanation |
| --- | --- | --- |
| No date in the reference | 52 | Screen failures have no date in the reference sources |
| Submitted date is later | 56 | It equals a DS date for all 56, and also a vital signs date for 42 |
| Submitted date is earlier | 7 | The reference uses an AE end date |

No submitted date is after the date of death. The README describes the choice of sources.

**ADSL-3.** The disposition records are withdrawal by subject (9), adverse event (4) and lost to follow-up (1). Resolved: the specification explicitly includes all disposition records as a source. For the loss to follow-up, the record may not show contact with the subject.

**ADSL-4.** AGEGR9, AGEGR9N, TRTSDTM, TRTSTMF, TRTEDTM, TRTETMF, ITTFL and LSTAVLDT have no label, while the variables copied from DM keep theirs. ADaMIG v1.3 defines labels for standard variables; the specification did not ask for labels. Values are not affected. Resolved: adding labels is a possible refinement for a full ADSL.

**ADSL-5.** ITTFL is "Y" when ARM is not missing. It is "Y" or "N" for every subject, never empty, which follows the ADaMIG v1.3 rule for population flags (section 3.1.4). Up to SDTMIG v3.2, ARM is populated for screen failures; since SDTMIG v3.3, ARM is left empty for a subject not assigned to an arm, with the reason in ARMNRS (secondary source for both statements: Pinnacle 21 (now Certara), ["Mapping Considerations for Screen Failure, Not Assigned, and Not Treated Subjects"](https://www.certara.com/blog/mapping-considerations-for-screen-failure-not-assigned-and-not-treated-subjects/) (2020); the current rule is verified in SDTMIG v3.4, DM section, page 64, while the earlier rule is supported by the secondary source only). `pharmaversesdtm::dm` instead stores "Screen Failure" in ARM for 52 subjects, following the convention before SDTMIG v3.3. The pilot data was built to SDTMIG 3.1.2, as recorded in the [define.xml of the CDISC pilot study](https://github.com/cdisc-org/sdtm-adam-pilot-project/blob/master/updated-pilot-submission-package/900172/m5/datasets/cdiscpilot01/tabulations/sdtm/define.xml) on the CDISC GitHub. ARMNRS is also present in this dataset: it is "SCREEN FAILURE" for the same 52 subjects and empty for the other 254, so the reason is recorded in both variables. Because ARM is never empty, the rule "Y if ARM is not missing" flags all 306 subjects; with an empty ARM for screen failures, the same rule would give 254. The README describes this rule and gives 254 as the alternative count. A possible refinement is to exclude these subjects explicitly.

**ADSL-6.** DOMAIN is present because all DM variables are kept, as stated in the script. The reference does not keep it.

**ADSL-7.** The reference uses a different age grouping, AGEGR1.

**ADSL-8.** The variables differ because the submitted version contains the DM variables and a defined set of derived variables, while the reference has a wider scope. LSTALVDT is not counted here, as it is covered by ADSL-1. ADaMIG v1.3 requires TRT01P in ADSL, while TRT01A is conditionally required: when the actual treatment does not match the planned treatment and the data are analysed as treated (Table 3.2.4). All applicable subject-level population flags must be present (section 3.1.4), so SAFFL would be required where the safety population is analysed. The task specification did not ask for TRT01P, TRT01A or SAFFL, so they were not derived. In this one-period study, TRT01P would be a copy of ARM, and TRT01A a copy of ACTARM. ARM and ACTARM differ for 12 of the 306 subjects, who were randomised to Xanomeline High Dose and treated with Xanomeline Low Dose. As the adverse-event outputs are presented by actual treatment, TRT01A would also be required here. Resolved: adding the three variables is a possible refinement for a full ADSL.

## Last known alive date

This section extends ADSL-2 and ADSL-3. Script: [04_last_alive_date.R](04_last_alive_date.R); results, with the source for each subject: [04_last_alive_date.txt](04_last_alive_date.txt).

The differences are a matter of specification. LSTAVLDT uses the sources named in the brief (vital signs, adverse event start, disposition and last treatment). The reference LSTALVDT uses the sources of the admiral ADSL template (adverse event start and end, laboratory tests and last treatment). This template (admiral 1.5.0) was used to build `pharmaverseadam::adsl`.

The plot shows the difference in days for each subject. Source colours are used only for the 63 subjects whose date differs from the reference (56 later, 7 earlier). The 191 subjects with the same date are light grey, and the 52 screen failures, which have no reference date, are shown separately.

![Difference in days between LSTAVLDT and the reference LSTALVDT for each subject; source colours mark the 63 subjects whose date differs](lstavldt_difference.png)

**Source of the date.** A disposition date equals LSTAVLDT for all 306 subjects. It is the only source for 71 subjects, including the 52 screen failures. For the other 235, at least one more source gives the same date, most often vital signs.

**Date of death.** Three subjects have a date of death, and it is the same in DM (DTHDTC) and DS. LSTAVLDT equals the date of death for all three. No subject has an LSTAVLDT after the date of death.

**Loss to follow-up, subject 01-703-1096.** LSTAVLDT is 2013-03-29, the date of the disposition record "UNABLE TO CONTACT PATIENT (LOST TO FOLLOW-UP)".

| Source | Latest date | Days before the disposition date |
| --- | --- | --- |
| Disposition | 2013-03-29 | - |
| Treatment end | 2013-03-16 | 13 |
| Vital signs | 2013-02-27 | 30 |
| Adverse event start | No records | - |
| Laboratory tests (not a source of LSTAVLDT) | 2013-02-23 | 34 |

The disposition date is 13 days after the latest date from the other LSTAVLDT sources. The subject visits dataset (SV) also has a Week 6 visit on 2013-03-29, but no vital signs, laboratory or ECG results are recorded on that date. All dates by source are in the results file. The specification includes all disposition records as a source; see [point 3](open_questions.md#3-disposition-dates-as-a-source-for-the-last-known-alive-date).

**Sensitivity check.** Without the two "LOST TO FOLLOW-UP" disposition records, the date changes for one of the 306 subjects: for 01-703-1096, it moves 13 days earlier to 2013-03-16, which equals the reference date.

## Adverse-event table

The counts in the HTML table were compared with independently derived counts of distinct subjects with TRTEMFL = "Y" and SAFFL = "Y", by TRT01A and overall. The key is level, AESOC, AETERM and arm.

| Level | Rows | Cells (three arms and overall) | Different |
| --- | --- | --- | --- |
| Any treatment-emergent event | 1 | 4 | 0 |
| System organ class | 23 | 92 | 0 |
| Term | 230 | 920 | 0 |

The denominators (86, 72, 96 and 254) match, and all 1016 percentages agree with n / N within rounding. Two parts of the logic are written differently and give the same result with this data:

- The table excludes screen failures through ACTARM; the independent counts use SAFFL. Both give 254 subjects.
- The table uses AETERM. AEDECOD is identical in all 1122 treatment-emergent records.

## Patients by worst adverse event severity

The plot of patients by worst severity ([script](05_worst_severity_plot.R), [results](05_worst_severity_plot.txt)) complements the requested plot because each patient is counted once and the arms are comparable as percentages.

![Patients by worst treatment-emergent adverse event severity, as a percentage of the safety population in each arm](worst_severity_by_arm.png)

## Check of the comparison scripts

Known changes were made in a temporary copy: a different DSDECOD and a deleted record in DS, a different AGE and TRTEDTM in ADSL, and a different count and percentage in the table. The scripts reported all of them.
