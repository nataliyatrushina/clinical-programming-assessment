"""Answer free-text questions about adverse events (AE).

The flow has three steps: ask -> parse -> execute.
    1. Ask:     give the question to the LLM (mock or Ollama). The real model
                gets a fixed task text (system prompt) and the question.
    2. Parse:   the LLM answers with JSON (target_column, filter_value).
    3. Execute: pandas filters the data and returns the patients.
"""

import json
import os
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

def load_data(path=DATA_FILE):
    """Read the AE data."""
    return pd.read_csv(path)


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
    question from the task text (system prompt) and the column description.
    To replace the mock, give the agent any function that takes the question
    and returns JSON text.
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

    def __call__(self, question):
        """Take the question and return JSON text, like a real LLM."""
        question = clean(question)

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


# --------------------------------------------------------------- Ollama LLM

# Choose the LLM: "mock" (default, no setup) or "ollama" (local model).
# You can also set the environment variable AGENT_MODE.
AGENT_MODE = os.environ.get("AGENT_MODE", "mock")

# The Ollama model can be changed with the environment variable OLLAMA_MODEL,
# for example qwen3:8b (run first: ollama pull qwen3:8b).
OLLAMA_MODEL = os.environ.get("OLLAMA_MODEL", "phi4-mini")
# The prompt has all possible values (about 1,800 tokens). The default context
# of Ollama can be smaller, so we ask for a bigger one.
OLLAMA_CONTEXT_SIZE = 8192

OLLAMA_NOT_RUNNING = (
    "Ollama is not running. Please start the Ollama app (or run 'ollama "
    f"serve') and make sure the model is there: ollama pull {OLLAMA_MODEL}"
)

# Ollama fills fixed slots, so it must decide about every one of them: the
# severity, the side effect and the body system (each a value or null). The
# code adds the column names and makes the list of conditions that
# parse_answer wants.
SLOT_COLUMNS = {
    "severity": "AESEV", "side_effect": "AETERM", "body_system": "AESOC",
}
OLLAMA_FORMAT = {
    "type": "object",
    "properties": {
        **{slot: {"type": ["string", "null"]} for slot in SLOT_COLUMNS},
        "message": {"type": ["string", "null"]},
    },
    "required": [*SLOT_COLUMNS, "message"],
}


def slots_to_conditions(text):
    """Turn the slots of the model into the usual JSON text.

    Text that is not in the slot form is returned as it is, so that
    parse_answer reports the problem.
    """
    try:
        answer = json.loads(text)
    except json.JSONDecodeError:
        return text
    if not isinstance(answer, dict):
        return text
    conditions = [
        MockLLM.answer(column, answer[slot])
        for slot, column in SLOT_COLUMNS.items()
        if answer.get(slot) is not None
    ]
    if not conditions:
        return MockLLM.answer(message=answer.get("message"))
    if answer.get("side_effect") is not None and answer.get("body_system") is not None:
        return MockLLM.answer(message=ONE_CONDITION)  # one of them is enough
    return conditions[0] if len(conditions) == 1 else f"[{', '.join(conditions)}]"


class OllamaLLM:
    """A real local LLM. It gets the question and returns JSON text.

    The task text (system prompt) is written once, when the object is made. It
    has the possible values of AESEV, AESOC and AETERM, so the model can use
    the exact words of the data. No patient rows are sent. The model does not
    remember anything, so the same task text goes with every question.
    """

    def __init__(self, ae, model=OLLAMA_MODEL, client=None):
        self.model = model
        self.client = client  # None: made when the first question comes
        values = "\n".join(
            f"Possible values of {column}: "
            + "; ".join(sorted(ae[column].dropna().unique()))
            for column in SCHEMA
        )
        columns = "\n".join(f"- {name}: {text}" for name, text in SCHEMA.items())
        # Short rules, one step at a time, values from the data.
        self.system_prompt = (
            "You turn a question about adverse events into a filter.\n\n"
            f"Columns:\n{columns}\n\n{values}\n\n"
            "Step 1. Find the conditions in the question. A condition is a "
            "severity (AESEV), a side effect (AETERM) or a body system "
            "(AESOC). Check the question for a severity word first. Then "
            "check it for a side effect or a body system. Every one that you "
            "find is a condition. Never leave out a severity word.\n"
            "Step 2. For each condition, choose the value from the lists above "
            "that has the same meaning. Write it exactly as in the list.\n"
            "Step 3. Fill the JSON object. Fill every field:\n"
            "- severity: MILD, MODERATE or SEVERE, only if one of the words "
            "mild, moderate or severe (or a word with the same meaning) is in "
            "the question. If there is no such word, severity is null. Never "
            "add a severity that the question does not have.\n"
            "- side_effect: the value of AETERM from the list if the question "
            "names a side effect, otherwise null.\n"
            "- body_system: the value of AESOC from the list if the question "
            "names a body system, otherwise null.\n"
            "A question can have a severity together with a side effect or a "
            "body system. Then fill both fields.\n"
            "Fill only one of side_effect and body_system. The other one "
            "must be null.\n"
            "- message: null, unless no value in the lists has the meaning "
            "of the question or the question is not about these columns. "
            "Then write a short message and use null in the other fields. Do "
            "not use a value that only looks similar.\n"
            "Do not ask for a severity. The question does not need one."
        )

    def __call__(self, question):
        try:
            if self.client is None:
                import ollama
                self.client = ollama.Client()
            response = self.client.chat(
                model=self.model,
                messages=[
                    {"role": "system", "content": self.system_prompt},
                    {"role": "user", "content": question},
                ],
                format=OLLAMA_FORMAT,
                options={"temperature": 0, "num_ctx": OLLAMA_CONTEXT_SIZE},
                think=False,  # no thinking text (for models like Qwen 3)
            )
        except ImportError as error:
            raise RuntimeError(
                "The package 'ollama' is missing: pip install ollama"
            ) from error
        except ConnectionError as error:
            raise RuntimeError(OLLAMA_NOT_RUNNING) from error
        except Exception as error:  # e.g. model not found, server error
            if error.__class__.__name__ in ("ResponseError", "RequestError"):
                raise RuntimeError(
                    f"Ollama error: {error}. Is the model there? "
                    f"ollama pull {self.model}"
                ) from error
            raise
        return slots_to_conditions(response["message"]["content"])


def make_llm(ae, mode=None, model=None):
    """Return the LLM function for the mode: "mock" or "ollama".

    For "ollama", model is the name of the Ollama model (default OLLAMA_MODEL).
    """
    mode = (mode or AGENT_MODE).lower()
    if mode == "mock":
        return MockLLM(ae)
    if mode == "ollama":
        return OllamaLLM(ae, model=model or OLLAMA_MODEL)
    raise ValueError(f'AGENT_MODE must be "mock" or "ollama", not "{mode}".')


def available_ollama_models(client=None):
    """Return the names of the models that Ollama has, or [] if there is no Ollama.

    The teal app uses it to offer only what works. An empty list means that
    Ollama is not installed, not running or has no model, so only the mock can
    be used. This function never raises an error.
    """
    try:
        if client is None:
            import ollama
            client = ollama.Client(timeout=3)
        return sorted(model["model"] for model in client.list()["models"])
    except Exception:  # not installed, not running, wrong answer: no Ollama
        return []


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


def value_in_data(ae, target_column, filter_value):
    """Is the value in the data? Same rules as matching_rows.

    AESEV and AETERM need a full value. For AESOC a part is enough. This
    stops a made-up value from giving "0 patients" like a real result.
    """
    data = ae[target_column].dropna().str.lower()
    value = filter_value.strip().lower()
    if target_column == "AESOC":
        return data.str.contains(value, regex=False).any()
    return (data == value).any()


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
    """Connect the three steps: ask, parse, execute."""

    def __init__(self, ae, llm=None, mode=None, model=None):
        self.ae = ae
        # llm is any function: question text in, JSON text out.
        # Without llm, the mode decides: "mock" (default) or "ollama".
        # With "ollama", model is the Ollama model (default OLLAMA_MODEL).
        self.llm = llm or make_llm(ae, mode, model)

    def ask(self, question):
        """Answer one question.

        If the question is not clear, count and subjects are None and
        message says what is missing. This is different from 0 patients.
        With two conditions, severity holds the extra AESEV value.
        """
        return self.run(parse_answer(self.llm(question)))

    def ask_value(self, target_column, filter_value):
        """Answer for one known value, without an LLM.

        The teal app uses it when someone clicks a value in the table. The
        result has the same form as the result of ask().
        """
        return self.run([{
            "target_column": target_column,
            "filter_value": filter_value,
            "message": None,
        }])

    def run(self, conditions):
        """Check the conditions and count the patients (steps 2 and 3)."""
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

        # Every value must exist in the data. A wrong column or a value that
        # is not a text is an error, and matching_rows reports it below.
        for condition in conditions:
            column, value = condition["target_column"], condition["filter_value"]
            if (column in SCHEMA and isinstance(value, str) and value.strip()
                    and not value_in_data(self.ae, column, value)):
                result["message"] = UNKNOWN_WORD
                return result

        result.update(filter_subjects(
            self.ae, answer["target_column"], answer["filter_value"], severity
        ))
        result["filter"] = " and ".join(
            f"{c['target_column']} = {c['filter_value']}" for c in conditions
        )
        return result
