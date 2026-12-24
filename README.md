> **Note (added after submission):** This branch shows the work that I submitted. Only this note is new. The submitted version is also saved under the tag [`submission-2026-12-14`](https://github.com/nataliyatrushina/clinical-programming-assessment/tree/submission-2026-12-14).
>
> I continued to work on the project after the submission. The branch [`question-4-python`](https://github.com/nataliyatrushina/clinical-programming-assessment/tree/question-4-python) contains extra validation, more results, Question 4 (Python) and a small teal app for it.

# Clinical programming assessment

| Folder and script | Inputs and purpose | Expected result |
| --- | --- | --- |
| [1 · SDTM disposition](question_1_sdtm/01_create_ds_domain.R) | Map raw disposition records from `pharmaverseraw::ds_raw` to standardised terms with `sdtm.oak`. | DS dataset with one record per disposition event |
| [2 · ADaM subject data](question_2_adam/create_adsl.R) | Start with demographics (DM) and use VS, EX, DS and AE from `pharmaversesdtm` to derive analysis variables with `admiral`. | ADSL dataset with one row per subject |
| [3 · Safety table](question_3_tlg/01_create_ae_summary_table.R), separate scripts for the table and figures| Summarise treatment-emergent adverse events by actual treatment and overall with `gtsummary`. | `ae_summary_table.html` |
| [3 · Safety figures](question_3_tlg/02_create_visualizations.R) | Plot severity by treatment and the ten most frequent adverse event terms with 95% confidence intervals using `ggplot2`. | `ae_severity_by_treatment.png`, `ae_top10_incidence.png` |
| 4 · Python bonus, optional | Not attempted. | – |

DS supports subject disposition reporting; the flow below is derived directly from the DS output.

```mermaid
flowchart TD
  A["Screened<br/>n = 306"] --> B["Screen failure<br/>n = 52"]
  A --> C["Randomised<br/>n = 254"]
  C --> D["Completed<br/>n = 110"]
  C --> E["Discontinued<br/>n = 144"]
  E -.- F["Reasons<br/>Adverse Event: 92<br/>Withdrawal by Subject: 27<br/>Study Terminated by Sponsor: 7<br/>Protocol Violation: 6<br/>Lack of Efficacy: 4<br/>Death: 3<br/>Physician Decision: 3<br/>Lost to Follow-Up: 2"]
```

The R questions are independent. Question 2 uses the packaged DS data. The Question 3 table uses `pharmaverseadam::adae` and `pharmaverseadam::adsl`; the figures use `pharmaverseadam::adae`.

Question 1: DSTERM is upper-cased for consistency with `pharmaversesdtm::ds`. DSSEQ differs from the reference only where two records share a DSSTDTC (ties are broken by DSTERM).

Question 2: TRTSDTM, TRTEDTM and their flags match `pharmaverseadam::adsl` exactly. ITTFL follows the specification literally ("Y" if ARM is not missing), so all 306 subjects are flagged, including the 52 screen failures; excluding them would give 254. LSTAVLDT uses the sources in the assessment specification (VS, AE start, DS, TRTEDTM) rather than those in the admiral vignette, so it differs from the reference `LSTALVDT` for 115 subjects. [`compare_with_reference.R`](question_2_adam/compare_with_reference.R) reproduces the treatment-variable check: 0 differences for TRTSDTM, TRTSTMF, TRTEDTM and TRTETMF (`compare_with_reference.log`).

Question 3: the table counts subjects with treatment-emergent AEs (`TRTEMFL == "Y"`), with denominators from ADSL excluding screen failures (N = 86 / 72 / 96, overall 254). The figures use all ADAE records, as in the sample outputs: the severity bars count events (301 / 436 / 454), and the top 10 incidence uses the 225 subjects in ADAE as denominator (the ADSL safety population of 254 would be the alternative). `ae_severity_by_treatment_v2.png` is an alternative presentation of the severity plot from the same data, with an ordinal colour scale and the total per arm above each bar; the original matches the sample in the brief. Each script writes a log next to its outputs in `question_3_tlg/`.

Question 4 (Python bonus) was not attempted.

Earlier drafts and the full working history are kept on the branch backup/pre-cleanup-2026-12-14.

## Setup

Use R 4.2.0 or later. Run this once in the R console to install current CRAN releases. The comments show the versions tested with R 4.6.2 on Windows.

```r
install.packages(c(
  "sdtm.oak",         # 0.2.0
  "pharmaverseraw",   # 0.1.1
  "admiral",          # 1.6.1
  "pharmaversesdtm",  # 1.6.0
  "pharmaverseadam",  # 1.4.0
  "dplyr",            # 1.2.1
  "tidyr",            # 1.3.2
  "stringr",          # 1.6.0
  "lubridate",        # 1.9.5
  "gtsummary",        # 2.7.0
  "gt",               # 1.4.0
  "ggplot2"           # 4.0.5
))
```

sdtm_ct.csv (study controlled terminology, from the pharmaverse examples) is in the repository root; run the scripts from the repository root.

## Use of AI tools

AI assistants (Claude, Claude Code) were used, as permitted by the
assessment, to explain CDISC concepts, draft code and review it. All code
was run, checked against the pharmaverse reference datasets and reviewed
by me.
