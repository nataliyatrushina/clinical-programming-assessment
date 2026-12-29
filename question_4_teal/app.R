# Question 4: a small teal app for the Python agent.
# Start it from the repository root: shiny::runApp("question_4_teal")
# The working folder of the app is question_4_teal/.

# ---- Python agent ----
# The agent does all the work. R only shows its answer.
python_folder <- "../question_4_python"
reticulate::use_virtualenv(file.path(python_folder, ".venv"), required = TRUE)
python_agent <- reticulate::import_from_path("clinical_trial_agent", python_folder)
python_examples <- reticulate::import_from_path("ask_question", python_folder)

# This agent has the data and the mock. It answers clicks (no LLM needed).
# The app does not use AGENT_MODE: the user chooses the model in the app.
agent <- python_agent$ClinicalTrialDataAgent(
  python_agent$load_data(), mode = "mock"
)

# The first line of a Python error, without colours and without the error type
first_error_line <- function(e) {
  text <- gsub("\033\\[[0-9;]*m", "", conditionMessage(e))
  sub("^[A-Za-z]*Error: ", "", strsplit(text, "\n")[[1]][1])
}

# The models that Ollama has. An empty vector means: no Ollama, only the mock.
ollama_models <- function() {
  as.character(unlist(python_agent$available_ollama_models()))
}

# Return the AE rows that match the answer. The filter itself runs in Python.
get_rows <- function(result) {
  keep <- python_agent$matching_rows(
    agent$ae, result$target_column, result$filter_value
  )
  if (!is.null(result$severity)) {
    keep <- keep & python_agent$matching_rows(agent$ae, "AESEV", result$severity)
  }
  agent$ae[as.vector(keep), c("USUBJID", "AESEV", "AETERM", "AESOC")]
}

# ---- teal module ----
question_ui <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(
    shiny::h2("Ask a question about adverse events"),
    shiny::uiOutput(ns("llm_ui")),
    # The button is only there when Ollama is not found
    shiny::conditionalPanel(
      "output.ollama_missing", ns = ns,
      shiny::actionButton(ns("check_ollama"), "Check Ollama again"),
      shiny::br(),
      shiny::br()
    ),
    shiny::p(shiny::strong("Example: "), shiny::textOutput(ns("example"), inline = TRUE)),
    shiny::actionButton(ns("next_example"), "Next example"),
    shiny::actionButton(ns("ask_example"), "Ask this example"),
    shiny::br(),
    shiny::br(),
    shiny::textInput(ns("question"), "Your question", width = "100%"),
    shiny::actionButton(ns("ask"), "Ask"),
    shiny::br(),
    shiny::br(),
    shiny::uiOutput(ns("answer")),
    DT::DTOutput(ns("table"))
  )
}

question_server <- function(id) {
  shiny::moduleServer(id, function(input, output, session) {
    # The examples from the Python list, one after the other
    examples <- as.character(unlist(python_examples$EXAMPLES))
    example_number <- shiny::reactiveVal(1)
    output$example <- shiny::renderText(examples[example_number()])
    shiny::observeEvent(
      input$next_example,
      example_number(example_number() %% length(examples) + 1)
    )

    # What the agent answers. Three things set it: the Ask button, the example
    # button and a click on a value in the table. A question goes to the LLM.
    # A click does not: the column and the value are known, so the agent
    # filters directly. This works the same in every mode.
    asked <- shiny::reactiveVal(NULL)
    ask <- function(question, column = NULL, value = NULL) {
      shiny::updateTextInput(session, "question", value = question)
      asked(list(question = question, column = column, value = value))
    }
    shiny::observeEvent(input$ask, ask(input$question))
    shiny::observeEvent(input$ask_example, ask(examples[example_number()]))

    # Which Ollama models can be used. This is checked when the page opens and
    # again when "Check Ollama again" is clicked. If the check itself fails,
    # the app still works with the mock.
    ollama_status <- shiny::reactive({
      input$check_ollama
      problem <- NULL
      models <- tryCatch(ollama_models(), error = function(e) {
        problem <<- first_error_line(e)
        character(0)
      })
      list(models = models, problem = problem)
    })
    # The button for another check is shown only when Ollama is not found
    output$ollama_missing <- shiny::renderText(
      if (length(ollama_status()$models) == 0) "yes" else ""
    )
    shiny::outputOptions(output, "ollama_missing", suspendWhenHidden = FALSE)

    # The model: the mock is always there. Ollama models are offered only if
    # Ollama is running.
    output$llm_ui <- shiny::renderUI({
      models <- ollama_status()$models
      problem <- ollama_status()$problem
      choices <- c("Mock (word list, always available)" = "mock")
      if (length(models) > 0) { # paste0() with no models would add "ollama:"
        choices <- c(choices, stats::setNames(
          paste0("ollama:", models), paste("Ollama:", models)
        ))
      }
      kept <- shiny::isolate(input$llm)
      shiny::tagList(
        shiny::selectInput(
          session$ns("llm"), "Model for typed questions", choices,
          selected = if (!is.null(kept) && kept %in% choices) kept else "mock"
        ),
        shiny::p(shiny::em(
          if (!is.null(problem)) {
            paste0(
              "Could not check Ollama (", problem, "). Only the mock is ",
              "possible. If you changed the Python code, restart R (Session > ",
              "Restart R) and start the app again."
            )
          } else if (length(models) == 0) {
            paste(
              "Ollama was not found, so only the mock is possible. Start",
              "Ollama and pull a model (for example: ollama pull phi4-mini),",
              "then click \"Check Ollama again\"."
            )
          } else {
            "Ollama was found. A click in the table never uses a model."
          }
        ))
      )
    })

    # One agent for each Ollama model, made when it is first used
    ollama_agents <- new.env()
    current_agent <- shiny::reactive({
      choice <- input$llm
      if (is.null(choice) || choice == "mock") {
        return(agent)
      }
      model <- sub("^ollama:", "", choice)
      if (is.null(ollama_agents[[model]])) {
        ollama_agents[[model]] <- python_agent$ClinicalTrialDataAgent(
          agent$ae, mode = "ollama", model = model
        )
      }
      ollama_agents[[model]]
    })

    result <- shiny::reactive({
      shiny::req(!is.null(asked()))
      if (!is.null(asked()$column)) {
        return(agent$ask_value(asked()$column, asked()$value))
      }
      # A problem (for example Ollama stopped) is shown as a message
      tryCatch(
        current_agent()$ask(asked()$question),
        error = function(e) list(message = first_error_line(e))
      )
    })

    output$answer <- shiny::renderUI({
      if (!is.null(result()$message)) {
        shiny::p(result()$message)
      } else {
        shiny::tagList(
          shiny::p(shiny::strong("Patients: "), result()$count),
          shiny::p(shiny::strong("Filter: "), result()$filter),
          shiny::p(
            shiny::em("Click a severity, side effect or body system in the",
                      "table to filter by that value. This happens",
                      "automatically and no model is used.")
          )
        )
      }
    })

    # No table if the agent gives a message
    rows <- shiny::reactive({
      shiny::req(is.null(result()$message))
      get_rows(result())
    })
    # No search box: it would be a second filter
    output$table <- DT::renderDT(
      rows(), rownames = FALSE, selection = "none",
      options = list(searching = FALSE)
    )

    # A click on a value shows a question about it and filters by that value.
    # Python finds the column and makes the question text. A patient ID has
    # no column, so nothing happens.
    shiny::observeEvent(input$table_cell_clicked, {
      cell <- input$table_cell_clicked
      shiny::req(length(cell) > 0, !is.null(cell$value))
      column <- python_examples$find_column(agent$ae, cell$value)
      shiny::req(!is.null(column))
      ask(
        python_examples$follow_up_question(agent$ae, cell$value),
        column = column, value = cell$value
      )
    })
  })
}

# ---- App ----
# Switch off teal extras that this small app does not need
options(
  teal.lockfile.mode = "disabled", # the project already has renv.lock
  teal.snapshot_manager.enable = FALSE
)

app <- teal::init(
  data = teal.data::teal_data(AE = agent$ae),
  modules = teal::modules(
    teal::module(
      label = "Adverse events",
      ui = question_ui,
      server = question_server,
      datanames = NULL # hides the filter panel
    )
  ),
  reporter = NULL # hides the report menu and button
)

shiny::shinyApp(app$ui, app$server)
