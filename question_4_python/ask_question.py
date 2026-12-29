"""Ask your own questions. Press Enter with no text to stop."""

import random

from clinical_trial_agent import ClinicalTrialDataAgent, load_data

EXAMPLES = [
    # The kinds are mixed on purpose, so "Next example" shows variety:
    # severity, side effect, body system, severity + side effect,
    # severity + body system
    "Which patients had severe adverse events?",
    "Which patients had nausea?",
    "Who had cardiac events?",
    "Who had a mild headache?",
    "Who had severe nervous system disorders?",
    "Who had events of mild intensity?",
    "Who had a skin rash?",
    "Which patients had kidney problems?",
    "Who had moderate nausea?",
    "How many patients had moderate cardiac problems?",
    "How many patients had itching?",
    "How many patients had psychiatric disorders?",
    "Which patients had mild fatigue?",
    "Which patients had mild psychiatric events?",
    "List patients with moderate dizziness",
]


def find_column(ae, value):
    """Return the column (AESEV, AETERM or AESOC) that has this value, or None.

    A patient ID, or any other value, gives None.
    """
    for column in ("AESEV", "AETERM", "AESOC"):
        if value in set(ae[column].dropna()):
            return column
    return None


def follow_up_question(ae, value):
    """Make a question from one value of the data, for example HEADACHE.

    The teal app shows it in the question box when someone clicks a value in
    the table. The click itself does not use an LLM: the app filters with
    agent.ask_value. A value that is not a severity, a side effect or a body
    system gives None.
    """
    column = find_column(ae, value)
    if column is None:
        return None
    if column == "AESEV":
        return f"Who had {value.lower()} adverse events?"
    return f"Who had {value.lower()}?"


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
