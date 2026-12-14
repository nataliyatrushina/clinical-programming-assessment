# Clinical programming assessment

Phase 1 contains setup and comment-only script placeholders. Run commands from
the repository root with R 4.2.0 or later.

```sh
Rscript --vanilla setup.R --install
Rscript --vanilla setup.R
```

The first command installs missing packages from CRAN into .Rlib. The second
checks that all selected packages load. Both record versions and sessionInfo()
in local session-info.txt. Versions are recorded but not pinned. Set R_LIBS=.Rlib
before starting subsequent R processes to include the local library.

On this Windows workstation use PowerShell for the equivalent checks.
The locale setting avoids startup warnings from the inherited C.UTF-8 locale.

```powershell
$env:LC_ALL = 'English_United States.utf8'
$env:R_LIBS = '.Rlib'
$r = 'C:\Program Files\R\R-4.5.1\bin\Rscript.exe'
& $r --vanilla setup.R --install
& $r --vanilla setup.R
```

## Project layout

- question_1_sdtm/01_create_ds_domain.R will create DS with sdtm.oak.
- question_2_adam/create_adsl.R will derive ADSL with admiral.
- question_3_tlg/01_create_ae_summary_table.R and 02_create_visualizations.R
  will produce the AE table and figures with gtsummary and ggplot2.
- question_4_python/ is reserved for the optional Python assistant.
- tests/ will hold independent verification checks.

Each R question has output/ and logs/ directories. Review generated files
before explicitly allowing them in Git. Keep source documents, data extracts,
local libraries, credentials and machine-specific reports private.

## Open specification issues

- The DS mock eCRF and General Notes were absent from the local materials.
  Review these before implementing DS. The assessment provides a fallback
  for study terminology.
- The ADSL overview and detailed instructions differ on missing seconds.
  Proposed interpretation follows the detailed rule because it distinguishes
  datetime storage from flagging. Fill seconds with zero and leave the flag
  blank when only seconds are missing.
- The bonus CSV filename suggests ADaM while the named source is SDTM AE.
  Confirm the source before implementing the assistant.
