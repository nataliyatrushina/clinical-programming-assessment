# Open questions

This document lists the open points from the [review](notes.md) and the choices made in the comparisons. None of the open points affects a count or value reported in the review.

## Open points

### 1. Name of the last known alive date

The submitted version uses LSTAVLDT; the reference uses LSTALVDT (ADSL-1).

**Status:** to be confirmed against the specification. A possible refinement is to rename the variable if the specification uses LSTALVDT.

### 2. Treatment and population variables in ADSL

TRT01P, TRT01A and SAFFL are in the reference but not in the submitted version (ADSL-8).

**Status:** to be confirmed against the specification. A possible refinement is to add the three variables.

### 3. Disposition dates as a source for the last known alive date

For 14 subjects, the submitted date is later than the reference date and is supported only by a disposition record, including one loss to follow-up (ADSL-3).

**Status:** to be confirmed against the specification. A possible refinement is to exclude disposition records that do not show contact with the subject.

### 4. Variable labels in ADSL

Eight derived variables have no label (ADSL-4). Values are not affected.

**Status:** possible refinement. Labels can be added when the dataset is saved.

### 5. References to the implementation guides

The following statements are to be verified against SDTMIG v3.4 and ADaMIG v1.3:

| Statement | Guide | Used in |
| --- | --- | --- |
| --SEQ ensures the uniqueness of subject records within a domain and may be any valid number | SDTMIG v3.4 | DS-1 |
| DSSPID is a permissible variable | SDTMIG v3.4 | DS-2 |
| ARM is null and ARMNRS gives the reason when a subject was not assigned to an arm | SDTMIG v3.4 | ADSL-5 |
| Standard variables have defined labels | ADaMIG v1.3 | ADSL-4 |
| TRT01P is a required ADSL variable | ADaMIG v1.3 | ADSL-8 |

**Status:** to be verified.

## Choices made in the comparisons

| Topic | Choice | Reason |
| --- | --- | --- |
| Key for DS | USUBJID and DSTERM; the comparison by USUBJID and DSSEQ is also included | DSSEQ depends on the sort order. USUBJID and DSTERM are unique in both datasets, so DSSEQ can be compared as a value |
| Last known alive date | Compared separately from the shared variables | The names differ, so a comparison by name would leave out 115 differences |
| Adverse-event counts | Distinct subjects with TRTEMFL = "Y" and SAFFL = "Y", by TRT01A, at the level of any event, AESOC and AETERM | The table shows subjects, not events, and uses AETERM |
| Source of the table counts | Read from the HTML file | The check covers the values as shown in the table |
| Scope | DS, ADSL and the adverse-event table | The figures were not compared |
