"""Score the agent on 22 questions. The expected counts come from the data.

Usage (in this folder):
    python evaluate_questions.py              # the mock
    python evaluate_questions.py ollama       # Ollama, model from OLLAMA_MODEL
PowerShell, another model:
    $env:OLLAMA_MODEL = "qwen3:8b"; python evaluate_questions.py ollama

The first 6 questions were used while the prompt was written. The other 16 were
written afterwards. A wrong number is worse than a message, so the table
shows both. "Stomach problems" is open to debate: the expected answer is the
body system GASTROINTESTINAL DISORDERS, but STOMACH DISCOMFORT is also a fair
reading of the question.
"""

import sys
import time

from clinical_trial_agent import ClinicalTrialDataAgent, filter_subjects, load_data

# (question, column, value, severity). column None: a message is expected.
QUESTIONS = [
    ("Which patients had moderate adverse events?", "AESEV", "MODERATE", None),
    ("Which patients had a headache?", "AETERM", "HEADACHE", None),
    ("How many patients had problems with the heart?", "AESOC", "CARDIAC DISORDERS", None),
    ("Who had a mild headache?", "AETERM", "HEADACHE", "MILD"),
    ("Who had itching?", "AETERM", "PRURITUS", None),
    ("Who had neck pain?", None, None, None),
    ("Who had mild fatigue?", "AETERM", "FATIGUE", "MILD"),
    ("Which patients had severe diarrhoea?", "AETERM", "DIARRHOEA", "SEVERE"),
    ("List patients with moderate dizziness", "AETERM", "DIZZINESS", "MODERATE"),
    ("Who experienced mild vomiting?", "AETERM", "VOMITING", "MILD"),
    ("How many patients had moderate cardiac problems?", "AESOC", "CARDIAC DISORDERS", "MODERATE"),
    ("Who had mild psychiatric events?", "AESOC", "PSYCHIATRIC DISORDERS", "MILD"),
    ("Who had severe nervous system disorders?", "AESOC", "NERVOUS SYSTEM DISORDERS", "SEVERE"),
    ("Patients with mild stomach problems?", "AESOC", "GASTROINTESTINAL DISORDERS", "MILD"),
    ("Which patients had fatigue?", "AETERM", "FATIGUE", None),
    ("Who had vomiting?", "AETERM", "VOMITING", None),
    ("Who had psychiatric disorders?", "AESOC", "PSYCHIATRIC DISORDERS", None),
    ("Which patients had kidney problems?", "AESOC", "RENAL AND URINARY DISORDERS", None),
    ("Who had mild adverse events?", "AESEV", "MILD", None),
    ("Who had severe events?", "AESEV", "SEVERE", None),
    ("Who had a moderate skin rash?", "AETERM", "RASH", "MODERATE"),
    ("Who had moderate nausea?", "AETERM", "NAUSEA", "MODERATE"),
]


def expected_count(ae, column, value, severity):
    """Count the patients from the data. None means: a message is expected."""
    if column is None:
        return None
    if column == "AESEV":
        return filter_subjects(ae, "AESEV", value)["count"]
    return filter_subjects(ae, column, value, severity)["count"]


def main(mode):
    ae = load_data()
    agent = ClinicalTrialDataAgent(ae, mode=mode)
    right = wrong_number = 0
    for question, column, value, severity in QUESTIONS:
        expected = expected_count(ae, column, value, severity)
        start = time.perf_counter()
        try:
            result = agent.ask(question)
            got = None if result["message"] else result["count"]
            shown = result["filter"] or result["message"]
        except (RuntimeError, ValueError) as error:  # e.g. Ollama not running
            got, shown = None, f"error: {error}"
        seconds = time.perf_counter() - start

        ok = got == expected
        right += ok
        wrong_number += (not ok) and got is not None
        print(f"{'OK   ' if ok else 'WRONG'} {question[:48]:48} "
              f"expected {str(expected):>4}  got {str(got):>4}  "
              f"[{str(shown)[:40]}] {seconds:.1f} s")

    print(f"\n{mode}: {right}/{len(QUESTIONS)} correct, "
          f"{wrong_number} with a wrong number")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "mock")
