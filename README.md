# Clinical programming assessment

**Work in progress.** The scripts outline the planned derivations. They contain comments only. The datasets, reports and execution logs are still pending.

## Reviewer guide

Questions 1–3 are required. Each folder uses the filenames specified in the assessment. Question 3 has separate scripts for the table and figures. Question 4 is optional.

| Folder and script | Inputs and purpose | Expected result |
| --- | --- | --- |
| [1 · SDTM disposition](question_1_sdtm/01_create_ds_domain.R) | Map raw disposition records from `pharmaverseraw::ds_raw` to standardized terms with `sdtm.oak`. | DS dataset with one record per disposition event |
| [2 · ADaM subject data](question_2_adam/create_adsl.R) | Start with demographics (DM) and use VS, EX, DS and AE from `pharmaversesdtm` to derive analysis variables with `admiral`. | ADSL dataset with one row per subject |
| [3 · Safety table](question_3_tlg/01_create_ae_summary_table.R) | Summarize treatment-emergent adverse events by actual treatment and overall with `gtsummary`. | `ae_summary_table.html` |
| [3 · Safety figures](question_3_tlg/02_create_visualizations.R) | Plot severity by treatment and the ten most frequent adverse event terms with 95% confidence intervals using `ggplot2`. | Two PNG figures |
| [4 · Python bonus](question_4_python/question_4.py) | Translate a question into a column and value, then filter adverse events with pandas. | Unique subject counts and IDs for three example queries |

The R questions are independent. Question 2 uses the packaged DS data. Both Question 3 scripts use `pharmaverseadam::adae` and `pharmaverseadam::adsl`, so the reviewer can work through the questions in any order.

## Setup

The assessment requires R 4.2.0 or later. We verified that all eight input datasets load on Windows with R 4.6.2 and the package versions below. Run this once in the R console to install the current CRAN releases. The comments record the versions checked here and do not pin them.

```r
install.packages(c(
  "sdtm.oak",         # 0.2.0
  "pharmaverseraw",   # 0.1.1
  "admiral",          # 1.6.1
  "pharmaversesdtm",  # 1.6.0
  "pharmaverseadam",  # 1.4.0
  "dplyr",            # 1.2.1
  "tidyr",            # 1.3.2
  "gtsummary",        # 2.7.0
  "gt",               # 1.4.0
  "ggplot2"           # 4.0.5
))
```

The Python bonus uses a local file named `adae.csv` sourced from `pharmaversesdtm::ae`. No Python setup is needed for the required questions.

## Review notes

- For Question 2, the detailed timing rule takes precedence. If only seconds are missing, store zero seconds and leave the imputation flag blank.
- For Question 3, count each subject once per term. Include subjects without events in the percentage denominators.
- Each required R script needs a successful execution log alongside its deliverables. Review outputs and logs before adding them to the public repository. The Git ignore rules exclude generated files, local reference documents and credentials by default.
