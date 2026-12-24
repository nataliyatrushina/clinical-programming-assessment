# Tests for the teal app. Run from the repository root:
#   Rscript question_4_teal/test_app.R

# app.R expects to run in its own folder
source("question_4_teal/app.R", chdir = TRUE)

shiny::testServer(question_server, {
  # Severity together with a side effect
  session$setInputs(question = "Who had a mild headache?", ask = 1)
  stopifnot(
    result()$count == 12,
    length(unique(rows()$USUBJID)) == 12,
    all(rows()$AESEV == "MILD"),
    all(rows()$AETERM == "HEADACHE"),
    identical(names(rows()), c("USUBJID", "AESEV", "AETERM", "AESOC")),
    # No matching row is missing
    nrow(rows()) == sum(agent$ae$AESEV == "MILD" & agent$ae$AETERM == "HEADACHE"),
    grepl("12", output$answer$html)
  )

  # A message: no table
  session$setInputs(question = "Who had neck pain?", ask = 2)
  stopifnot(
    grepl("I do not know this word", output$answer$html),
    inherits(try(rows(), silent = TRUE), "try-error")
  )

  # The table has the same patients as the agent for all example questions
  for (i in seq_along(python_examples$EXAMPLES)) {
    session$setInputs(question = python_examples$EXAMPLES[i], ask = 2 + i)
    stopifnot(setequal(rows()$USUBJID, result()$subjects))
  }
})

cat("All app tests passed.\n")
