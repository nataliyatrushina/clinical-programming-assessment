"""Ask your own questions. Press Enter with no text to stop."""

import random

from clinical_trial_agent import ClinicalTrialDataAgent, load_data

EXAMPLES = [
    # Severity
    "Which patients had severe adverse events?",
    "Who had events of mild intensity?",
    # Side effects
    "Which patients had nausea?",
    "Who had a skin rash?",
    "How many patients had itching?",
    # Body systems
    "Who had cardiac events?",
    "Which patients had kidney problems?",
    "How many patients had psychiatric disorders?",
    # Severity and side effect
    "Who had a mild headache?",
]


def follow_up_question(ae, value):
    """Make a question from one value of the data, for example HEADACHE.

    The app uses it when someone clicks a value in the table. A value that
    is not a severity, a side effect or a body system (for example a patient
    ID) gives None.
    """
    for column in ("AESEV", "AETERM", "AESOC"):
        if value in set(ae[column].dropna()):
            if column == "AESEV":
                return f"Who had {value.lower()} adverse events?"
            return f"Who had {value.lower()}?"
    return None


def main():
    agent = ClinicalTrialDataAgent(load_data())
    example = None

    while True:
        # Show a new example, not the same one twice in a row.
        example = random.choice([e for e in EXAMPLES if e != example])
        print("Example:", example)
        question = input("Your question (Enter to stop): ").strip()
        if not question:
            break

        try:
            result = agent.ask(question)
        except RuntimeError as error:  # for example: Ollama is not running
            print(error)
            print()
            continue
        if result["message"]:
            print(result["message"])
        else:
            print("Filter:  ", result["filter"])
            print("Patients:", result["count"])
            print("IDs:     ", ", ".join(result["subjects"]))
        print()


if __name__ == "__main__":
    main()
