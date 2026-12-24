# Question 4: a small teal app for the Python agent.
# Start it from the repository root: shiny::runApp("question_4_teal")
# The working folder of the app is question_4_teal/.

# ---- Python agent ----
# The agent does all the work. R only shows its answer.
python_folder <- "../question_4_python"
reticulate::use_virtualenv(file.path(python_folder, ".venv"), required = TRUE)
python_agent <- reticulate::import_from_path("clinical_trial_agent", python_folder)
python_examples <- reticulate::import_from_path("ask_question", python_folder)

agent <- python_agent$ClinicalTrialDataAgent(python_agent$load_data())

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
    shiny::textOutput(ns("example")),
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
    # One random example from the Python list
    output$example <- shiny::renderText(
      paste("Example:", sample(python_examples$EXAMPLES, 1))
    )

    # Ask the agent only when the button is clicked
    result <- shiny::eventReactive(input$ask, agent$ask(input$question))

    output$answer <- shiny::renderUI({
      if (!is.null(result()$message)) {
        shiny::p(result()$message)
      } else {
        shiny::tagList(
          shiny::p(shiny::strong("Patients: "), result()$count),
          shiny::p(shiny::strong("Filter: "), result()$filter)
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
      rows(), rownames = FALSE, options = list(searching = FALSE)
    )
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
