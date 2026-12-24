> Note: The submitted version of this project is preserved unchanged on main and under the tag submission-2026-12-14. This branch contains a review of that version against the pharmaverse reference datasets, continued in small steps. Open questions are listed in [validation/open_questions.md](validation/open_questions.md).

# Clinical programming assessment

This repository contains R programs that map raw disposition data to SDTM, derive an ADaM subject-level dataset, and summarise adverse events in a table and figures. The results are reviewed against the pharmaverse reference datasets.

## Contents

- [Repository structure](#repository-structure)
- [Question 1: SDTM disposition](#question-1-sdtm-disposition)
- [Question 2: ADaM ADSL](#question-2-adam-adsl)
- [Question 3: Adverse event tables and figures](#question-3-adverse-event-tables-and-figures)
- [Question 4: Python bonus](#question-4-python-bonus)
- [Question 4: teal app](#question-4-teal-app)
- [Setup](#setup)
- [Use of AI tools](#use-of-ai-tools)

## Repository structure

| Folder and script | Inputs and purpose | Expected result |
| --- | --- | --- |
| [1 · SDTM disposition](question_1_sdtm/01_create_ds_domain.R) | Map raw disposition records from `pharmaverseraw::ds_raw` to standardised terms with `sdtm.oak`. | DS dataset with one record per disposition event |
| [2 · ADaM subject data](question_2_adam/create_adsl.R) | Start with demographics (DM) and use VS, EX, DS and AE from `pharmaversesdtm` to derive analysis variables with `admiral`. | ADSL dataset with one row per subject |
| [3 · Safety table](question_3_tlg/01_create_ae_summary_table.R), separate scripts for the table and figures| Summarise treatment-emergent adverse events by actual treatment and overall with `gtsummary`. | `ae_summary_table.html` |
| [3 · Safety figures](question_3_tlg/02_create_visualizations.R) | Plot severity by treatment and the ten most frequent adverse event terms with 95% confidence intervals using `ggplot2`. | `ae_severity_by_treatment.png`, `ae_top10_incidence.png` |
| [4 · Python bonus, optional](question_4_python/clinical_trial_agent.py) | Turn a free-text question about adverse events into a pandas filter, currently with a mock LLM. | Number of matching patients and their IDs |
| [4 · teal app, optional](question_4_teal/app.R) | Ask the Python agent questions in a small `teal` app. | Number of patients, the filter and the matching rows |

The R questions are independent of each other. The review is described in [validation/notes.md](validation/notes.md).

## Question 1: SDTM disposition

### Approach

- Map the raw disposition records (`pharmaverseraw::ds_raw`) to the DS domain with `sdtm.oak`.
- Standardise terms with the study controlled terminology in [sdtm_ct.csv](sdtm_ct.csv).

### Outputs

- [ds.csv](question_1_sdtm/ds.csv): DS dataset with one record per disposition event ([log](question_1_sdtm/run.log)).

DS supports subject disposition reporting; the flow below is derived directly from the DS output ([script](question_1_sdtm/02_disposition_flow.R)).

```mermaid
flowchart TD
  A["Screened<br/>n = 306"] --> B["Screen failure<br/>n = 52"]
  A --> C["Randomised<br/>n = 254"]
  C --> D["Completed<br/>n = 110"]
  C --> E["Discontinued<br/>n = 144"]
  E -.- F["Reasons<br/>Adverse Event: 92<br/>Withdrawal by Subject: 27<br/>Study Terminated by Sponsor: 7<br/>Protocol Violation: 6<br/>Lack of Efficacy: 4<br/>Death: 3<br/>Physician Decision: 3<br/>Lost to Follow-Up: 2"]
```

### Key decisions

- DSTERM is upper-cased for consistency with `pharmaversesdtm::ds`.
- DSSEQ is assigned within each subject after sorting by DSSTDTC; ties are broken by DSTERM.

### Review against the reference

- All 850 records match `pharmaversesdtm::ds`. Among the shared variables, only DSSEQ values differ (274 records in 137 subjects), always where records of a subject share the same DSSTDTC.
- Details: [DS](validation/notes.md#ds) in the notes.

## Question 2: ADaM ADSL

### Approach

- Start with demographics (DM) and derive the analysis variables with `admiral`. The brief refers to the [admiral ADSL article (vignette)](https://pharmaverse.github.io/admiral/cran-release/articles/adsl.html) for guidance.
- Use VS, EX, DS and AE from `pharmaversesdtm`; DS is the packaged dataset, not the Question 1 output.

### Outputs

- [adsl.csv](question_2_adam/adsl.csv) and [adsl.rds](question_2_adam/adsl.rds): ADSL dataset with one row per subject, 306 in total ([log](question_2_adam/run.log)).

### Key decisions

- **ITTFL** follows the specification literally ("Y" if ARM is not missing). All 306 subjects are flagged, including the 52 screen failures; excluding them would give 254.
- In `pharmaversesdtm::dm`, screen failures have ARM = "Screen Failure" (the convention before SDTMIG v3.3) as well as ARMNRS = "SCREEN FAILURE". Since SDTMIG v3.3, ARM is left empty for subjects not assigned to an arm, and the rule would then give 254. Here, ARM is never empty, so all 306 subjects are flagged.
- **LSTAVLDT** (last known alive date) uses the sources in the specification, which differ from those in the admiral ADSL template.

### Review against the reference

- All 306 subjects match `pharmaverseadam::adsl`, and no values differ in the 31 shared variables. This includes TRTSDTM, TRTSTMF, TRTEDTM and TRTETMF, which are also checked separately ([script](question_2_adam/compare_with_reference.R), [log](question_2_adam/compare_with_reference.log)).
- LSTAVLDT differs from the reference `LSTALVDT` for 115 subjects. The different sources explain all 115.
- Details: [ADSL](validation/notes.md#adsl) and [last known alive date](validation/notes.md#last-known-alive-date) in the notes.

Sources of the last known alive date:

| Source | This project (task specification) | admiral ADSL template |
| --- | --- | --- |
| Vital signs | yes | no |
| Disposition | yes | no |
| Lab tests | no | yes |
| Adverse event end | no | yes |
| Adverse event start | yes | yes |
| Last treatment (valid dose) | yes | yes |

Difference in days for each subject: 191 dates are the same, 56 are later and 7 are earlier than the reference, and the 52 screen failures have no reference date.

![Difference in days between LSTAVLDT and the reference LSTALVDT for each subject; source colours mark the 63 subjects whose date differs](validation/lstavldt_difference.png)

## Question 3: Adverse event tables and figures

### Approach

- Summarise treatment-emergent adverse events with `gtsummary`, using `pharmaverseadam::adae` and `pharmaverseadam::adsl`.
- Plot severity by treatment and the ten most frequent terms with `ggplot2`, using `pharmaverseadam::adae`.

### Outputs

- [ae_summary_table.html](question_3_tlg/ae_summary_table.html): summary table by actual treatment and overall ([log](question_3_tlg/01_create_ae_summary_table.log)).
- [ae_severity_by_treatment.png](question_3_tlg/ae_severity_by_treatment.png): severity by treatment, matching the sample in the brief ([log for the figures](question_3_tlg/02_create_visualizations.log)).
- [ae_severity_by_treatment_v2.png](question_3_tlg/ae_severity_by_treatment_v2.png): alternative presentation of the same data, with an ordinal colour scale and the total per arm above each bar.
- [ae_top10_incidence.png](question_3_tlg/ae_top10_incidence.png): ten most frequent terms with 95% confidence intervals.

The plot of patients by worst severity ([script](validation/05_worst_severity_plot.R), [results](validation/05_worst_severity_plot.txt)) complements the requested plot because each patient is counted once and the arms are comparable as percentages. It reproduces the table's counts of patients with any treatment-emergent event (65, 84 and 68 for Placebo, Xanomeline Low Dose and Xanomeline High Dose).

![Patients by worst treatment-emergent adverse event severity, as a percentage of the safety population in each arm](validation/worst_severity_by_arm.png)

### Key decisions

- **Table:** counts subjects with treatment-emergent events (`TRTEMFL == "Y"`). Denominators come from ADSL and exclude screen failures: N = 86 / 72 / 96 for Placebo / Xanomeline High Dose / Xanomeline Low Dose, overall 254.
- **Requested figures:** use all ADAE records, as in the sample outputs.
  - The severity bars count events (301 / 436 / 454, in the same arm order).
  - The top 10 incidence uses the 225 subjects in ADAE as denominator; the ADSL safety population of 254 would be the alternative.

### Review against the reference

- All 1016 counts in the table match counts derived separately from the same source data, which confirms the counting logic, filters and denominators. All percentages agree within rounding. The requested figures were not compared.
- Details: [adverse-event table](validation/notes.md#adverse-event-table) in the notes.

## Question 4: Python bonus

This optional question was added after the submission. An agent takes a free-text question about adverse events and returns the number of matching patients and their IDs.

**The LLM is a mock.** It looks up words in a list and does not understand language. The flow (prompt, parse, execute) is complete, so a real LLM can replace the mock later.

**Current status:** The agent works with a mock in place of a real language model. The mock uses a word list made from the data. It understands questions about severity, side effects and body systems, and a severity together with one of the other two, for example "mild headache".

**Planned next step:** Replace the mock with a small local language model, for example with Ollama. Then no API key is needed, and the questions stay on the computer. The filter does not need to change.

### Files

- `clinical_trial_agent.py`: column description, mock LLM, filter function and the class `ClinicalTrialDataAgent`
- `run_examples.py`: runs three example questions and prints the results
- `ask_question.py`: asks for your own questions and prints the results
- `show_word_list.py`: saves all words that the mock knows in `word_list.csv` (this file is not in the repository)
- `test_clinical_trial_agent.py`: tests for pytest
- `adae.csv`: the input data. It is an export of `pharmaversesdtm::ae`, so it is SDTM data, although the name looks like an ADaM dataset. The task uses this name.

### How to run it

Tested with Python 3.14 on Windows. Run in PowerShell from the repository root:

```powershell
python -m venv question_4_python\.venv
question_4_python\.venv\Scripts\Activate.ps1
python -m pip install -r question_4_python\requirements.txt
python question_4_python\run_examples.py
python -m pytest question_4_python
```

To ask your own question, run:

```powershell
python question_4_python\ask_question.py
```

The script shows an example that you can copy, then asks for your question. Press Enter with no text to stop. To see which words the mock knows, run `python question_4_python\show_word_list.py` and open `word_list.csv`.

If `adae.csv` is missing, create it in R:

```r
write.csv(pharmaversesdtm::ae, "question_4_python/adae.csv", row.names = FALSE, na = "")
```

### Approach

1. **Prompt:** the description of `AESEV`, `AETERM` and `AESOC` and the question go into one text.
2. **Parse:** the LLM returns JSON with `target_column` and `filter_value`. For a severity together with a side effect or body system, it returns a list with two of these objects. An optional `message` asks the user for missing information.
3. **Execute:** the code checks the column and filters the data. `AESEV` and `AETERM` must match the full value; for `AESOC` a part is enough. Two conditions must be true in the same row, because one row is one event: a patient with a mild headache and a severe rash does not count for "severe headache". Each patient is counted once.

### Example results

| Question | Filter | Patients |
| --- | --- | ---: |
| Which patients had moderate adverse events? | `AESEV` = MODERATE | 136 |
| Which patients had a headache? | `AETERM` = HEADACHE | 16 |
| How many patients had problems with the heart? | `AESOC` = CARDIAC DISORDERS | 44 |

### Limits

- A question can have one severity, one side effect or one body system, or one severity together with one of the other two. Two side effects, such as "headache and nausea", are not supported, because it is not clear if this means "and" or "or".
- The mock knows only the values in the data and a few everyday words. It ignores many other words: "women with headache" is read as `HEADACHE`. Check the filter that is shown with each result.
- Word combinations stay together. "Neck pain" is not in the data, so it is not shortened to `PAIN`; the agent asks for another word. If the first word is a body system, the agent uses that: "eye pain" finds all patients with `EYE DISORDERS`, not only those with pain. Only the word directly before the name is checked, so "pain in the neck" is still read as `PAIN`.
- "Itching" finds only the term `PRURITUS`, not related terms such as `APPLICATION SITE PRURITUS`.
- Negations, comparisons and "serious" events are not supported. The agent asks the user to reformulate.

## Question 4: teal app

A small `teal` app for the Python agent. You type a question and click "Ask". The app shows the number of different patients, the filter and the matching rows. If the question is not clear, it shows the message of the agent and no table.

The app calls the Python agent with `reticulate`, so the logic exists only once. The `teal` filter panel is hidden, because a second filter would make the numbers confusing. One patient can have several events, so the table can have more rows than patients.

### How to start it

1. Install the R packages with `renv::restore()` (see [Setup](#setup)).
2. Create the Python environment `question_4_python/.venv` (see [How to run it](#how-to-run-it)).
3. Open R in the repository root and run:

```r
shiny::runApp("question_4_teal")
```

Run the tests from the repository root with `Rscript question_4_teal/test_app.R`.

## Setup

The scripts were tested with R 4.6.2 on Windows. The package versions are recorded in `renv.lock`. Open R in the repository root (`renv` is set up automatically the first time) and run this once to install them into a project library:

```r
renv::restore()
```

sdtm_ct.csv (study controlled terminology, from the pharmaverse examples) is in the repository root; run the scripts from the repository root.

## Use of AI tools

AI assistants (Claude, Claude Code) were used, as permitted by the
assessment, to explain CDISC concepts, draft code and review it. All code
was run, checked against the pharmaverse reference datasets and reviewed
by me.
