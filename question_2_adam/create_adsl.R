# Question 2 | Planned ADSL derivations
# Start with DM and summarize each source by subject before joining to DM.
# This preserves subjects without events and prevents duplicate ADSL rows.
# AGEGR9 and AGEGR9N pair <18, 18 - 50 and >50 with 1, 2 and 3 respectively.
# Set ITTFL to Y when ARM is populated and N otherwise.
#
# TRTSDTM uses the earliest complete exposure date with a positive dose or
# a zero dose of placebo. Fill missing time components with zero before sorting.
# Leave TRTSTMF blank if seconds are the only missing component.
#
# LSTAVLDT takes the latest complete date across vital signs with a result,
# AE onset, disposition and last valid treatment (TRTEDTM). Leave it missing
# when no source provides a qualifying date.
