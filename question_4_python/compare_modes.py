"""Ask the same questions with the mock and with Ollama. Show both results.

This script needs Ollama to run. The normal tests do not need it.
The answers are shown as they are, also the wrong ones.
"""

import time

from clinical_trial_agent import ClinicalTrialDataAgent, load_data

# (question, expected number of patients; None = a message, no number)
QUESTIONS = [
    ("Which patients had moderate adverse events?", 136),
    ("Which patients had a headache?", 16),
    ("How many patients had problems with the heart?", 44),
    ("Who had a mild headache?", 12),
    ("Who had itching?", 57),
    ("Who had neck pain?", None),
]


def run(agent, question):
    """Return (shown result, seconds) for one question."""
    start = time.perf_counter()
    try:
        result = agent.ask(question)
        shown = result["filter"] and f"{result['count']}  ({result['filter']})"
        shown = shown or f"message: {result['message']}"
    except (RuntimeError, ValueError) as error:
        shown = f"error: {error}"
    return shown, time.perf_counter() - start


if __name__ == "__main__":
    ae = load_data()
    agents = {
        "mock": ClinicalTrialDataAgent(ae, mode="mock"),
        "ollama": ClinicalTrialDataAgent(ae, mode="ollama"),
    }
    for question, expected in QUESTIONS:
        print(f"Question: {question}")
        print(f"Expected: {'a message, no number' if expected is None else expected}")
        for name, agent in agents.items():
            shown, seconds = run(agent, question)
            print(f"{name:>8}: {shown}   [{seconds:.1f} s]")
        print()
