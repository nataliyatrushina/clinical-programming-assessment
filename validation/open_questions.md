# Open questions

This document lists the points raised in the [review](notes.md) and the choices made in the comparisons. Points 1 to 4 are resolved against the specification; point 5 is open for one statement only. None of the points affects a count or value reported in the review.

## Points raised in the review

### 1. Name of the last known alive date

The submitted version uses LSTAVLDT; the reference uses LSTALVDT (ADSL-1).

**Status:** resolved. The specification uses the name LSTAVLDT.

### 2. Treatment and population variables in ADSL

TRT01P, TRT01A and SAFFL are in the reference but not in the submitted version (ADSL-8).

ADaMIG v1.3 requires TRT01P in ADSL, while TRT01A is conditionally required: when the actual treatment does not match the planned treatment and the data are analysed as treated (Table 3.2.4). All applicable subject-level population flags must be present (section 3.1.4), so SAFFL would be required where the safety population is analysed. The task specification did not ask for TRT01P, TRT01A or SAFFL, so they were not derived. In this one-period study, TRT01P would be a copy of ARM, and TRT01A a copy of ACTARM. ARM and ACTARM differ for 12 of the 306 subjects, who were randomised to Xanomeline High Dose and treated with Xanomeline Low Dose. As the adverse-event outputs are presented by actual treatment, TRT01A would also be required here.

**Status:** resolved. Adding the three variables is a possible refinement for a full ADSL.

### 3. Disposition dates as a source for the last known alive date

For 14 subjects, the submitted date is later than the reference date and is supported only by a disposition record, including one loss to follow-up (ADSL-3).

**Status:** resolved. The specification explicitly includes all disposition records as a source. For the loss to follow-up, the record may not show contact with the subject.

**Possible refinement:** SDTMIG v3.4 (section 6.2.4, DS assumption 4b; reference verified) states that the disposition date is the date the phase was completed, which is not necessarily a date of contact. Including all disposition records, as the specification requires, can therefore give a last known alive date without contact, for example for loss to follow-up. A refinement would be to exclude such records. The effect of leaving out the loss to follow-up records is reported in the [notes](notes.md#last-known-alive-date).

### 4. Variable labels in ADSL

Eight derived variables have no label (ADSL-4). Values are not affected. The ADaMIG defines labels for standard variables; the specification did not ask for labels.

**Status:** resolved. Adding labels is a possible refinement for a full ADSL.

### 5. References to the implementation guides

The following statements refer to the guides:

| Statement | Guide | Used in | Status |
| --- | --- | --- | --- |
| --SEQ ensures the uniqueness of subject records within a domain and may be any valid number | SDTMIG v3.4, section 6.2.4, page 156 | DS-1 | Verified |
| DSSPID is a permissible variable | SDTMIG v3.4, section 6.2.4, page 156 | DS-2 | Verified |
| The disposition date is the date the phase was completed | SDTMIG v3.4, section 6.2.4, DS assumption 4b | Point 3 | Verified |
| Since SDTMIG v3.3, ARM is empty and ARMNRS gives the reason when a subject was not assigned to an arm | SDTMIG v3.4, DM section, page 64, rows ARM, ACTARM and ARMNRS | ADSL-5 | Verified |
| Before SDTMIG v3.3, screen failures have "Screen Failure" in ARM | SDTMIG 3.1.2 | ADSL-5 | Supported by the secondary source only |
| The ADaMIG gives a label for each standard variable, and labels are at most 40 characters | ADaMIG v1.3, section 3.1.1 (page 15) and the variable tables in section 3.2 | ADSL-4 | Verified |
| TRT01P is a required ADSL variable: TRTxxP has Core = Req, at least TRT01P is required, and it may be derived from DM.ARM. TRTxxA has Core = Cond: it is required when the actual treatment does not match the planned treatment and there is an analysis of the data as treated | ADaMIG v1.3, Table 3.2.4 (ADSL treatment variables), page 23 | ADSL-8 | Verified |
| Subject-level population flags are "Y" or "N", and empty values are not allowed; all applicable subject-level population flags must be present in ADSL | ADaMIG v1.3, section 3.1.4, page 19 | ADSL-5, ADSL-8 | Verified |

Secondary source for both statements on ARM, the rule up to SDTMIG v3.2 (ARM populated for screen failures) and the change from SDTMIG v3.3 (ARM empty, reason in ARMNRS): Pinnacle 21 (now Certara), ["Mapping Considerations for Screen Failure, Not Assigned, and Not Treated Subjects"](https://www.certara.com/blog/mapping-considerations-for-screen-failure-not-assigned-and-not-treated-subjects/) (2020). The current rule is verified in SDTMIG v3.4; the rule before v3.3 is supported by this source only.

**Status:** seven statements are verified. Only the statement about the rule before SDTMIG v3.3 remains supported by a secondary source.

## Choices made in the comparisons

| Topic | Choice | Reason |
| --- | --- | --- |
| Key for DS | USUBJID and DSTERM; the comparison by USUBJID and DSSEQ is also included | DSSEQ depends on the sort order. USUBJID and DSTERM are unique in both datasets, so DSSEQ can be compared as a value |
| Last known alive date | Compared separately from the shared variables | The names differ, so a comparison by name would leave out 115 differences |
| Adverse-event counts | Distinct subjects with TRTEMFL = "Y" and SAFFL = "Y", by TRT01A, at the level of any event, AESOC and AETERM | The table shows subjects, not events, and uses AETERM |
| Source of the table counts | Read from the HTML file | The check covers the values as shown in the table |
| Scope | DS, ADSL and the adverse-event table | The figures were not compared with a reference |
