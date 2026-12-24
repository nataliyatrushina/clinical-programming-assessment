"""Answer free-text questions about adverse events (AE).

The flow has three steps: prompt -> parse -> execute.
    1. Prompt:  put the column description and the question into one text.
    2. Parse:   the LLM answers with JSON (target_column, filter_value).
    3. Execute: pandas filters the data and returns the patients.
"""

import json
import re
from pathlib import Path

import pandas as pd

# The data file is next to this script, so the working folder does not matter.
DATA_FILE = Path(__file__).resolve().parent / "adae.csv"

# Column description for the LLM. Only these columns may be filtered.
SCHEMA = {
    "AESEV": (
        "Severity (intensity) of the adverse event: MILD, MODERATE or SEVERE. "
        "This is not the same as a 'serious' event."
    ),
    "AETERM": (
        "Name of one side effect or condition, in capitals and British "
        "spelling, for example HEADACHE, PRURITUS or DIARRHOEA."
    ),
    "AESOC": (
        "Body system (organ class) of the adverse event, for example CARDIAC "
        "DISORDERS or SKIN AND SUBCUTANEOUS TISSUE DISORDERS."
    ),
}

QUESTION_LABEL = "Question: "


def load_data(path=DATA_FILE):
    """Read the AE data."""
    return pd.read_csv(path)


# ---------------------------------------------------------------- 1. Prompt

def build_prompt(question):
    """Put the column description and the question into one prompt."""
    columns = "\n".join(f"- {name}: {text}" for name, text in SCHEMA.items())
    return (
        "You translate a question about adverse events into a filter.\n"
        f"Columns:\n{columns}\n\n"
        "Answer only with JSON that has these keys:\n"
        "- target_column: one of the columns above, or null\n"
        "- filter_value: the value to search for, or null\n"
        "- message: a short question to the user if the value is missing or "
        "the question is not clear, otherwise null\n"
        "The question can have one severity (AESEV) together with one side "
        "effect (AETERM) or one body system (AESOC). Then return a list with "
        "two of these JSON objects. Both must be true for the same event.\n"
        "Other combinations, such as two side effects, are not allowed: "
        "return one object with null values and a message. Do not guess.\n\n"
        f"{QUESTION_LABEL}{question}"
    )


# ----------------------------------------------------------------- Mock LLM

# Words in AESOC names that do not point to one body system.
AESOC_STOP_WORDS = {
    "and", "disorders", "system", "general", "conditions", "administration",
    "site", "tissue", "procedural", "procedures", "medical", "complications",
    "circumstances", "social", "unspecified", "incl", "benign",
}

# Everyday words, written by hand: word -> (column, value in the data).
EVERYDAY_WORDS = {
    "heart": ("AESOC", "CARDIAC DISORDERS"),
    "stomach": ("AESOC", "GASTROINTESTINAL DISORDERS"),
    "lung": ("AESOC", "RESPIRATORY, THORACIC AND MEDIASTINAL DISORDERS"),
    "kidney": ("AESOC", "RENAL AND URINARY DISORDERS"),
    "liver": ("AESOC", "HEPATOBILIARY DISORDERS"),
    "itching": ("AETERM", "PRURITUS"),
    "application site itching": ("AETERM", "APPLICATION SITE PRURITUS"),
    "skin rash": ("AETERM", "RASH"),
    "fever": ("AETERM", "PYREXIA"),
    "diarrhea": ("AETERM", "DIARRHOEA"),
    "tiredness": ("AETERM", "FATIGUE"),
    "shortness of breath": ("AETERM", "DYSPNOEA"),
    "high blood pressure": ("AETERM", "HYPERTENSION"),
    "heart attack": ("AETERM", "MYOCARDIAL INFARCTION"),
    "stomach pain": ("AETERM", "ABDOMINAL PAIN"),
}

# General words show the column, but they give no value.
GENERAL_WORDS = {
    "severity": "AESEV",
    "intensity": "AESEV",
    "how severe": "AESEV",
    "body system": "AESOC",
    "organ": "AESOC",
    "side effect": "AETERM",
    "adverse event": "AETERM",
}

ASK_FOR_VALUE = {
    "AESEV": "Which severity do you want: mild, moderate or severe?",
    "AETERM": "Which side effect do you want, for example headache?",
    "AESOC": "Which body system do you want, for example cardiac or skin?",
}

# One simple filter cannot answer questions with these words
# ("without headache", "worse than mild", "serious events").
UNSUPPORTED_WORDS = {
    "not", "no", "without", "never", "except", "excluding", "didn", "don",
    "than", "least", "worse", "higher", "above", "below", "serious",
}

# Normal words before a side effect. They are not part of its name.
NORMAL_WORDS = set(
    "a an any the some all this that these their had has have having got get "
    "with of for from by in on to as at is was were are be been and or also "
    "about like only ever experienced experiencing reported reporting "
    "developed suffered suffering felt feel called named show find list count "
    "me patient patients subject subjects people anyone who many".split()
)

UNKNOWN_WORD = (
    "I do not know this word. Maybe it is not in the data. "
    "Please try another word."
)
REFORMULATE = (
    "I did not understand the question. Please reformulate it and name one "
    "severity, one side effect or one body system."
)
ONE_CONDITION = (
    "Please ask about one side effect or one body system only. "
    "You can add one severity, for example: mild headache."
)


def clean(text):
    """Use small letters and replace punctuation with single spaces."""
    return " ".join(re.sub(r"[^a-z0-9]+", " ", text.lower()).split())


class MockLLM:
    """A mock, not a real LLM: it only looks up words in a list.

    The word list is not the final solution. A real LLM understands the
    question from the column description in the prompt. To replace the mock,
    give the agent any function that takes the prompt and returns JSON text.
    """

    def __init__(self, ae):
        self.names = {}  # full names: phrase -> (column, value)
        self.words = {}  # single AESOC words: word -> (column, value)

        # Full values from the data.
        for column in SCHEMA:
            for value in ae[column].dropna().unique():
                self.names[clean(value)] = (column, value)

        # Useful single words from AESOC. Skip words found in two body systems.
        word_values = {}
        for value in ae["AESOC"].dropna().unique():
            for word in set(clean(value).split()) - AESOC_STOP_WORDS:
                word_values.setdefault(word, []).append(value)
        for word, values in word_values.items():
            if len(values) == 1:
                self.words[word] = ("AESOC", values[0])

        # Everyday words. AESOC words are weaker than AETERM names.
        for word, (column, value) in EVERYDAY_WORDS.items():
            target = self.words if column == "AESOC" else self.names
            target[word] = (column, value)

    def __call__(self, prompt):
        """Take the prompt and return JSON text, like a real LLM."""
        question = clean(prompt.split(QUESTION_LABEL, 1)[1])

        if UNSUPPORTED_WORDS & set(question.split()):
            return self.answer(message=REFORMULATE)

        # Remove general words first, so "how severe" is not read as SEVERE.
        general, rest = self.find(GENERAL_WORDS, question)
        # Then find the severity. It can stand together with another name.
        severities = {w: t for w, t in self.names.items() if t[0] == "AESEV"}
        severity, rest = self.find(severities, rest.replace("#", ","))
        # Full names come before single AESOC words.
        found, rest = self.find(self.names, rest.replace("#", ","))
        if not any(column == "AETERM" for column, _ in found):
            found |= self.find(self.words, rest)[0]

        if len(severity) > 1 or len(found) > 1:
            return self.answer(message=ONE_CONDITION)
        if found:
            column, value = found.pop()
            # "What severity was the headache?" gives no severity value.
            if "AESEV" in general and not severity:
                return self.answer(message=ONE_CONDITION)
            # Keep "neck pain" together: look at the word before the name.
            before = set(re.findall(r"(\w+) #", rest)) - NORMAL_WORDS
            if column == "AETERM" and before:
                systems, _ = self.find(self.words, " ".join(before))
                if len(before) > 1 or len(systems) != 1:
                    return self.answer(message=UNKNOWN_WORD)
                column, value = systems.pop()  # "eye pain": body system eye
            if severity:  # two conditions: a list with two objects
                first = self.answer(*severity.pop())
                return f"[{first}, {self.answer(column, value)}]"
            return self.answer(column, value)
        if severity:
            return self.answer(*severity.pop())

        # Only general words: ask for the value.
        for column in ("AESEV", "AESOC", "AETERM"):
            if column in general:
                return self.answer(column, message=ASK_FOR_VALUE[column])
        return self.answer(message=REFORMULATE)

    @staticmethod
    def find(phrases, text):
        """Return the targets of all phrases in the text, and the rest.

        The longest phrase comes first. It is then cut out of the text, so
        "application site pruritus" does not also give "pruritus".
        """
        found = set()
        for phrase in sorted(phrases, key=len, reverse=True):
            # \b = whole words only; s? = also accept a simple plural.
            text, count = re.subn(rf"\b{phrase}s?\b", "#", text)
            if count:
                found.add(phrases[phrase])
        return found, text

    @staticmethod
    def answer(column=None, value=None, message=None):
        """Write the answer as JSON text."""
        return json.dumps({
            "target_column": column,
            "filter_value": value,
            "message": message,
        })


# ----------------------------------------------------------------- 2. Parse

def parse_answer(text):
    """Check the JSON text of the LLM and return a list of 1 or 2 conditions."""
    try:
        answer = json.loads(text)
    except json.JSONDecodeError as error:
        raise ValueError("The LLM did not return valid JSON.") from error
    conditions = answer if isinstance(answer, list) else [answer]
    if len(conditions) not in (1, 2):
        raise ValueError("The LLM must return one or two conditions.")
    for condition in conditions:
        if not isinstance(condition, dict) or not {
            "target_column", "filter_value"
        } <= condition.keys():
            raise ValueError(
                "The LLM answer needs target_column and filter_value."
            )
    # Two conditions: exactly one of them must be the severity.
    columns = [condition["target_column"] for condition in conditions]
    if len(columns) == 2 and columns.count("AESEV") != 1:
        raise ValueError("Two conditions must include exactly one severity.")
    return conditions


# --------------------------------------------------------------- 3. Execute

def matching_rows(ae, target_column, filter_value):
    """Return True or False for each row: does it match the condition?"""
    if target_column not in SCHEMA:
        raise ValueError(f"Column not allowed: {target_column}")
    if not isinstance(filter_value, str) or not filter_value.strip():
        raise ValueError("The filter value must be a text and not empty.")

    # Compare in small letters.
    data = ae[target_column].str.lower()
    value = filter_value.strip().lower()

    if target_column == "AESOC":
        return data.str.contains(value, regex=False, na=False)  # a part
    return data == value  # the full value


def filter_subjects(ae, target_column, filter_value, severity=None):
    """Return the number of different patients and the list of their IDs.

    With a severity, both conditions must be true in the same row, because
    one row is one event.
    """
    rows = matching_rows(ae, target_column, filter_value)
    if severity is not None:
        rows = rows & matching_rows(ae, "AESEV", severity)

    # One patient can have many events, so keep each ID once.
    ids = sorted(ae.loc[rows, "USUBJID"].unique())
    return {"count": len(ids), "subjects": ids}


# -------------------------------------------------------------------- Agent

class ClinicalTrialDataAgent:
    """Connect the three steps: prompt, parse, execute."""

    def __init__(self, ae, llm=None):
        self.ae = ae
        # llm is any function: prompt text in, JSON text out.
        self.llm = llm or MockLLM(ae)

    def ask(self, question):
        """Answer one question.

        If the question is not clear, count and subjects are None and
        message says what is missing. This is different from 0 patients.
        With two conditions, severity holds the extra AESEV value.
        """
        prompt = build_prompt(question)
        conditions = parse_answer(self.llm(prompt))
        # Put the severity last, so the main condition is always the first.
        conditions.sort(key=lambda c: c["target_column"] == "AESEV")
        answer = conditions[0]
        severity = conditions[1]["filter_value"] if len(conditions) == 2 else None
        result = {
            "target_column": answer["target_column"],
            "filter_value": answer["filter_value"],
            "severity": severity,
            "filter": None,  # all conditions as text
            "count": None,
            "subjects": None,
            "message": None,
        }
        for condition in conditions:
            if None in (condition["target_column"], condition["filter_value"]):
                result["message"] = condition.get("message") or REFORMULATE
                return result

        result.update(filter_subjects(
            self.ae, answer["target_column"], answer["filter_value"], severity
        ))
        result["filter"] = " and ".join(
            f"{c['target_column']} = {c['filter_value']}" for c in conditions
        )
        return result
