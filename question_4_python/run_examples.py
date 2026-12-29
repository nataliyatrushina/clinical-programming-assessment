"""Test script: ask 3 example questions and print the results."""

from clinical_trial_agent import ClinicalTrialDataAgent, load_data

QUESTIONS = [
    # Severity
    "Which patients had moderate adverse events?",
    # Side effect
    "Which patients had a headache?",
    # Body system
    "How many patients had problems with the heart?",
]

if __name__ == "__main__":
    agent = ClinicalTrialDataAgent(load_data())

    for question in QUESTIONS:
        print("Question:", question)
        try:
            result = agent.ask(question)
        except RuntimeError as error:  # for example: Ollama is not running
            print("Error:   ", error)
            print()
            break
        if result["message"]:
            print("Message: ", result["message"])
        else:
            print("Filter:  ", result["target_column"], "=", result["filter_value"])
            print("Patients:", result["count"])
            print("IDs:     ", ", ".join(result["subjects"]))
        print()
