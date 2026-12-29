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

  # The example button goes through all examples and then starts again
  n <- length(python_examples$EXAMPLES)
  first <- output$example
  seen <- first
  for (i in seq_len(n - 1)) {
    session$setInputs(next_example = i)
    seen <- c(seen, output$example)
  }
  stopifnot(
    setequal(seen, python_examples$EXAMPLES),
    length(unique(seen)) == n
  )
  session$setInputs(next_example = n)
  stopifnot(identical(output$example, first))

  # "Ask this example" answers the example that is shown
  session$setInputs(ask_example = 1)
  stopifnot(identical(result()$subjects, agent$ask(first)$subjects))

  # A click on a value in the table asks a new question about it
  session$setInputs(
    table_cell_clicked = list(row = 1, col = 2, value = "HEADACHE")
  )
  stopifnot(result()$filter == "AETERM = HEADACHE", result()$count == 16)
  session$setInputs(
    table_cell_clicked = list(row = 1, col = 1, value = "MILD")
  )
  stopifnot(result()$filter == "AESEV = MILD", result()$count == 191)
  session$setInputs(
    table_cell_clicked = list(row = 1, col = 3, value = "CARDIAC DISORDERS")
  )
  stopifnot(result()$filter == "AESOC = CARDIAC DISORDERS", result()$count == 44)

  # A click on a patient ID does nothing
  session$setInputs(
    table_cell_clicked = list(row = 1, col = 0, value = rows()$USUBJID[1])
  )
  stopifnot(result()$filter == "AESOC = CARDIAC DISORDERS")

  # A click never uses the LLM: with an LLM that always fails, every value
  # still gives exactly the clicked value and the right patients.
  original_llm <- agent$llm
  agent$llm <- function(question) stop("a click must not use the LLM")
  clicks <- 0
  for (column in c("AESEV", "AETERM", "AESOC")) {
    for (value in unique(agent$ae[[column]])) {
      clicks <- clicks + 1
      session$setInputs(
        table_cell_clicked = list(row = 1, col = 1, value = value)
      )
      expected <- unique(agent$ae$USUBJID[agent$ae[[column]] == value])
      stopifnot(
        result()$filter == paste(column, "=", value),
        is.null(result()$severity),
        setequal(result()$subjects, expected)
      )
    }
  }
  agent$llm <- original_llm
  stopifnot(clicks == 268)

  # The model list: the mock is always there. Ollama models are offered only
  # when Ollama is found. A fake list is used, so the test does not need Ollama.
  real_ollama_models <- ollama_models
  assign("ollama_models", function() c("alpha:1", "beta:2"), envir = globalenv())
  session$setInputs(check_ollama = 1)
  html <- output$llm_ui$html
  stopifnot(
    grepl("Mock", html),
    grepl("ollama:alpha:1", html),
    grepl("ollama:beta:2", html),
    grepl("Ollama was found", html),
    !identical(output$ollama_missing, "yes")  # no button when Ollama is found
  )
  assign("ollama_models", function() character(0), envir = globalenv())
  session$setInputs(check_ollama = 2)
  html <- output$llm_ui$html
  stopifnot(
    grepl("Mock", html),
    !grepl("ollama:", html),
    grepl("only the mock is possible", html),
    identical(output$ollama_missing, "yes")  # the button is shown
  )
  # A check that fails (for example an old Python module in the R session)
  # does not break the app: only the mock is offered and the problem is shown
  assign(
    "ollama_models",
    function() reticulate::py_eval("clinical_trial_agent_missing_name"),
    envir = globalenv()
  )
  session$setInputs(check_ollama = 3)
  html <- output$llm_ui$html
  stopifnot(
    grepl("Could not check Ollama", html),
    grepl("Only the mock is possible", html),
    !grepl("ollama:", html),
    !grepl("\033", html, fixed = TRUE),
    identical(output$ollama_missing, "yes")
  )
  assign("ollama_models", real_ollama_models, envir = globalenv())

  # A chosen Ollama model that cannot be reached gives a clear message. Then
  # the mock answers the same question again.
  reticulate::py_run_string(
    "import os; os.environ['OLLAMA_HOST'] = 'http://localhost:59999'"
  )
  session$setInputs(
    llm = "ollama:phi4-mini", question = "Who had a headache?", ask = 100
  )
  stopifnot(grepl("Ollama is not running", result()$message))
  reticulate::py_run_string("import os; del os.environ['OLLAMA_HOST']")
  session$setInputs(llm = "mock")
  stopifnot(result()$count == 16, is.null(result()$message))
})

cat("All app tests passed.\n")
