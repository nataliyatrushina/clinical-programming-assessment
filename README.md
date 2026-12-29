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
| [4 · Python bonus, optional](question_4_python/clinical_trial_agent.py) | Turn a free-text question about adverse events into a pandas filter, with a mock LLM (default) or a local model with Ollama. | Number of matching patients and their IDs |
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

An agent answers free-text questions about adverse events. It returns the number of matching patients and their IDs.

**How it works:** question → LLM (mock, or a local model with Ollama) → JSON → check → pandas filter → number of patients and IDs

**Example:** "Who had a mild headache?" gives 12 patients. Both conditions must be true for the same event.

```json
[{"target_column": "AESEV", "filter_value": "MILD", "message": null},
 {"target_column": "AETERM", "filter_value": "HEADACHE", "message": null}]
```

### How to run it

Run these commands in PowerShell from the repository root (tested with Python 3.14):

```powershell
# Setup
python -m venv question_4_python\.venv
question_4_python\.venv\Scripts\Activate.ps1
python -m pip install -r question_4_python\requirements.txt

python question_4_python\run_examples.py   # 3 example questions
python question_4_python\ask_question.py   # your own question
python -m pytest question_4_python         # tests
```

The mock is the default. It needs no setup, and the tests never need Ollama.

### Question 4: local model with Ollama

A real local model can answer instead of the mock. The model only turns the question into a filter. Pandas does the counting, and the model never sees patient rows.

Setup: install [Ollama](https://ollama.com), start it, and pull a model. The default is `phi4-mini`.

```powershell
ollama pull phi4-mini
$env:AGENT_MODE = "ollama"            # "mock" is the default
python question_4_python\ask_question.py

# Another model:
ollama pull qwen3:8b
$env:OLLAMA_MODEL = "qwen3:8b"
python question_4_python\evaluate_questions.py ollama
```

Without Ollama, only the mock works. It is the default, and the tests and the examples need nothing else. Ollama must be installed on the computer that runs the code, and it needs at least one model (`ollama pull phi4-mini`). The app lists only the models that this Ollama has. It does not search other computers. To use an Ollama on another computer, set `OLLAMA_HOST` before you start (in a new R session for the app), for example `$env:OLLAMA_HOST = "http://other-pc:11434"`. This setup was not tested.

How it works:

- **Task text:** a fixed text (system prompt) has the columns and all real values of `AESEV`, `AETERM` and `AESOC`. The question is sent as the user message. Temperature is 0 and the context size is 8192.
- **Answer format:** the model fills fixed fields (`severity`, `side_effect`, `body_system`, `message`). The code turns them into the same JSON as the mock.
- **Checks:** the old checks still apply. A value that is not in the data gives a message, not "0 patients". If Ollama is not running, a clear message is shown.

`evaluate_questions.py` asks 22 questions and compares the counts with the data. The last run:

| LLM | Correct | Wrong number shown |
|---|---|---|
| mock | 22/22 | 0 |
| `qwen3:8b` | 20/22 | 2 |
| `phi4-mini` | 18/22 | 4 |

The mock was written while looking at these questions, so its score is not a fair test. A small model can still pick a real but wrong value, for example `PAIN IN EXTREMITY` for "neck pain". Always check the filter in the answer.

### Question 4: teal app

The app shows the answer and the matching rows. "Next example" goes through the example questions one by one, and "Ask this example" asks the one that is shown. A click on a severity, side effect or body system in the table shows a question about that value and filters by it directly. A click never uses the language model, so it gives the same result in every mode. A menu chooses the model for typed questions: the mock is always there, and the models of Ollama are offered only when Ollama is running. If it is not found, the app says that only the mock is possible, and "Check Ollama again" looks once more. It needs the Python setup above and the R packages (see [Setup](#setup)). Run this in R from the repository root:

```r
shiny::runApp("question_4_teal")
```

### Limits and next step

- The mock uses a word list. It is not a real language model.
- An unclear question gets a message, not a guess. The mock can still overlook words that it does not know, so check the filter in the answer.
- Neither the mock nor the local models handle spelling mistakes, for example "sever" for "severe".
- The input file `adae.csv` is an export of `pharmaversesdtm::ae`.
- The local models are small. Their wrong answers are different from the mock's. A bigger model or a spelling check could be the next step.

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
