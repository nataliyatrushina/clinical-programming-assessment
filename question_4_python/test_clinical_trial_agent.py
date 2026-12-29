"""Tests for the agent. Run: python -m pytest question_4_python"""

import json

import pandas as pd
import pytest

from ask_question import EXAMPLES, find_column, follow_up_question
from clinical_trial_agent import (
    EVERYDAY_WORDS,
    OLLAMA_MODEL,
    OLLAMA_FORMAT,
    SCHEMA,
    UNKNOWN_WORD,
    ClinicalTrialDataAgent,
    available_ollama_models,
    MockLLM,
    OllamaLLM,
    filter_subjects,
    load_data,
    parse_answer,
    slots_to_conditions,
)


@pytest.fixture(scope="module")
def ae():
    return load_data()


@pytest.fixture(scope="module")
def agent(ae):
    return ClinicalTrialDataAgent(ae)


# Data

def test_data_size(ae):
    assert len(ae) == 1191
    assert ae["USUBJID"].nunique() == 225
    assert ae["AESEV"].nunique() == 3
    assert ae["AESOC"].nunique() == 23
    assert ae["AETERM"].nunique() == 242


def test_everyday_words_point_to_real_values(ae):
    for column, value in EVERYDAY_WORDS.values():
        assert value in set(ae[column])


# Prompt

def test_task_text_has_columns_and_values(ae):
    system = OllamaLLM(ae).system_prompt
    assert all(column in system for column in SCHEMA)
    assert "HEADACHE" in system and "CARDIAC DISORDERS" in system


# Filter

@pytest.mark.parametrize("column, value", [
    ("AESEV", "MODERATE"),
    ("AETERM", "HEADACHE"),
    ("AESOC", "CARDIAC DISORDERS"),
])
def test_filter_matches_a_separate_count(ae, column, value):
    # Count again with a plain Python loop, without the pandas filter.
    expected = {i for i, v in zip(ae["USUBJID"], ae[column]) if v == value}
    result = filter_subjects(ae, column, value)
    assert result["subjects"] == sorted(expected)
    assert result["count"] == len(expected) > 0


def test_filter_ignores_capital_letters(ae):
    assert filter_subjects(ae, "AESEV", "moderate") == filter_subjects(
        ae, "AESEV", "MODERATE"
    )


def test_part_is_enough_only_for_aesoc(ae):
    assert filter_subjects(ae, "AESOC", "cardiac") == filter_subjects(
        ae, "AESOC", "CARDIAC DISORDERS"
    )
    assert filter_subjects(ae, "AETERM", "headach")["count"] == 0
    assert filter_subjects(ae, "AESEV", "moder")["count"] == 0


def test_no_patient_is_not_an_error(ae):
    assert filter_subjects(ae, "AETERM", "BROKEN WING") == {
        "count": 0, "subjects": []
    }


def test_wrong_column_is_an_error(ae):
    with pytest.raises(ValueError, match="Column not allowed"):
        filter_subjects(ae, "USUBJID", "01-701-1015")


@pytest.mark.parametrize("value", ["", "  ", None, 5])
def test_bad_value_is_an_error(ae, value):
    with pytest.raises(ValueError):
        filter_subjects(ae, "AESOC", value)


# Mock LLM

@pytest.mark.parametrize("question, column, value", [
    ("Which patients had moderate adverse events?",
     "AESEV", "MODERATE"),
    ("Who had HEADACHES?", "AETERM", "HEADACHE"),
    ("Who had itching?", "AETERM", "PRURITUS"),
    ("Who had a skin rash?", "AETERM", "RASH"),
    ("Who had cardiac events?", "AESOC", "CARDIAC DISORDERS"),
    ("Who had heart problems?", "AESOC", "CARDIAC DISORDERS"),
    ("Who had Parkinson's disease?", "AETERM", "PARKINSON'S DISEASE"),
    # The longest name wins.
    ("Who had application site pruritus?", "AETERM", "APPLICATION SITE PRURITUS"),
    ("Who had a heart attack?", "AETERM", "MYOCARDIAL INFARCTION"),
    # A full AETERM name comes before a single AESOC word.
    ("Who had a skin ulcer?", "AETERM", "SKIN ULCER"),
    ("Who had a rash on the skin?", "AETERM", "RASH"),
    # Almost the same name in two columns.
    ("Who had a cardiac disorder?", "AETERM", "CARDIAC DISORDER"),
    ("Who had cardiac disorders?", "AESOC", "CARDIAC DISORDERS"),
])
def test_mock_finds_column_and_value(ae, question, column, value):
    answer = json.loads(MockLLM(ae)(question))
    assert (answer["target_column"], answer["filter_value"]) == (column, value)


@pytest.mark.parametrize("question, column", [
    ("Show me the severity.", "AESEV"),
    ("How severe were the events?", "AESEV"),
    ("Which body system?", "AESOC"),
    ("Who had side effects?", "AETERM"),
])
def test_general_word_asks_for_the_value(agent, question, column):
    result = agent.ask(question)
    assert result["target_column"] == column
    assert result["filter_value"] is None
    assert result["count"] is None
    assert result["message"].startswith("Which")


@pytest.mark.parametrize("question", [
    "What is the weather today?",
    "",
    "Who had headache and nausea?",
    "What severity was the headache?",
    "Who had respiratory infections?",
    "Who did not have a headache?",
    "Who had events worse than mild?",
    "Who had serious events?",
])
def test_unknown_or_unclear_question_is_not_guessed(agent, question):
    result = agent.ask(question)
    assert result["target_column"] is None
    assert result["count"] is None
    assert result["message"]


def test_word_combination_stays_together(agent):
    # "neck pain" is not in the data and "neck" is not a body system.
    result = agent.ask("Who had neck pain?")
    assert result["message"] == UNKNOWN_WORD
    assert result["count"] is None
    # Normal words before a name are not part of the name.
    for question in ("Who had pain?", "Who had a pain?", "Had anyone any pain?"):
        assert agent.ask(question)["filter_value"] == "PAIN"
    # The full name is in the data.
    assert agent.ask("Who had back pain?")["filter_value"] == "BACK PAIN"
    # "eye pain" is not in the data, but "eye" is a body system.
    assert agent.ask("Who had eye pain?")["filter_value"] == "EYE DISORDERS"


@pytest.mark.parametrize("question", EXAMPLES)
def test_example_questions_work(agent, question):
    result = agent.ask(question)
    assert result["message"] is None
    assert result["count"] > 0


# Severity together with a side effect or a body system

@pytest.mark.parametrize("question, severity, column, value", [
    ("Who had a severe headache?", "SEVERE", "AETERM", "HEADACHE"),
    ("Who had a mild headache?", "MILD", "AETERM", "HEADACHE"),
    ("Who had a headache of mild severity?", "MILD", "AETERM", "HEADACHE"),
    ("Who had a mild skin disorder?", "MILD", "AESOC",
     "SKIN AND SUBCUTANEOUS TISSUE DISORDERS"),
])
def test_two_conditions(ae, agent, question, severity, column, value):
    # The LLM returns a list with two objects.
    answer = json.loads(agent.llm(question))
    assert [(a["target_column"], a["filter_value"]) for a in answer] == [
        ("AESEV", severity), (column, value)
    ]
    # Count again with a plain Python loop.
    rows = zip(ae["USUBJID"], ae["AESEV"], ae[column])
    expected = {i for i, s, v in rows if s == severity and v == value}
    result = agent.ask(question)
    assert result["subjects"] == sorted(expected)
    assert f"{column} = {value}" in result["filter"]
    assert f"AESEV = {severity}" in result["filter"]


def test_both_conditions_must_be_in_the_same_row():
    small = pd.DataFrame({
        "USUBJID": ["P1", "P1", "P2"],
        "AESEV": ["MILD", "SEVERE", "SEVERE"],
        "AETERM": ["HEADACHE", "RASH", "HEADACHE"],
        "AESOC": ["NERVOUS SYSTEM DISORDERS",
                  "SKIN AND SUBCUTANEOUS TISSUE DISORDERS",
                  "NERVOUS SYSTEM DISORDERS"],
    })
    # P1 has a mild headache and a severe rash, but no severe headache.
    result = ClinicalTrialDataAgent(small).ask("Who had a severe headache?")
    assert result["subjects"] == ["P2"]


@pytest.mark.parametrize("question", [
    "Who had a mild headache and nausea?",
    "Who had a mild or severe headache?",
    "Who had mild neck pain?",
])
def test_unclear_combination_is_not_guessed(agent, question):
    result = agent.ask(question)
    assert result["count"] is None
    assert result["message"]


def test_two_side_effects_from_llm_are_an_error():
    one = '{"target_column": "AETERM", "filter_value": "RASH"}'
    with pytest.raises(ValueError, match="exactly one severity"):
        parse_answer(f"[{one}, {one}]")


# Agent with another LLM

def test_llm_can_be_replaced(ae):
    def other_llm(question):
        return '{"target_column": "AESEV", "filter_value": "severe"}'

    result = ClinicalTrialDataAgent(ae, llm=other_llm).ask("Any question")
    assert result["count"] == filter_subjects(ae, "AESEV", "SEVERE")["count"]


def test_wrong_column_from_llm_is_an_error(ae):
    def bad_llm(question):
        return '{"target_column": "AGE", "filter_value": "50"}'

    with pytest.raises(ValueError, match="Column not allowed"):
        ClinicalTrialDataAgent(ae, llm=bad_llm).ask("Any question")


@pytest.mark.parametrize("text", ["no JSON", "[]", '{"target_column": "AESEV"}'])
def test_bad_llm_answer_is_an_error(text):
    with pytest.raises(ValueError):
        parse_answer(text)


# Ollama LLM (a fake client is used, so Ollama does not need to run)

class FakeClient:
    """Stands in for the Ollama client and keeps what it was asked."""

    def __init__(self, content='{"severity": "MILD", "side_effect": null, '
                 '"body_system": null, "message": null}', error=None):
        self.content, self.error, self.calls = content, error, []

    def chat(self, **kwargs):
        if self.error:
            raise self.error
        self.calls.append(kwargs)
        return {"message": {"content": self.content}}


def test_default_mode_is_mock(ae):
    assert isinstance(ClinicalTrialDataAgent(ae).llm, MockLLM)


def test_wrong_mode_is_an_error(ae):
    with pytest.raises(ValueError, match="AGENT_MODE"):
        ClinicalTrialDataAgent(ae, mode="gpt")


def test_ollama_request_has_values_and_settings(ae):
    client = FakeClient()
    agent = ClinicalTrialDataAgent(ae, llm=OllamaLLM(ae, client=client))
    result = agent.ask("Who had mild events?")
    assert result["count"] == filter_subjects(ae, "AESEV", "MILD")["count"]

    call = client.calls[0]
    assert call["model"] == "phi4-mini"
    assert call["options"]["temperature"] == 0
    assert call["options"]["num_ctx"] >= 8192
    assert call["format"] == OLLAMA_FORMAT
    assert call["think"] is False
    system, user = call["messages"]
    assert system["role"] == "system" and user["role"] == "user"
    assert user["content"] == "Who had mild events?"  # only the question
    assert "HEADACHE" in system["content"]
    assert "CARDIAC DISORDERS" in system["content"]
    assert "MODERATE" in system["content"]
    assert ae["USUBJID"].iloc[0] not in system["content"]  # no patient rows


def test_ollama_answer_is_checked(ae):
    client = FakeClient("this is not JSON")
    with pytest.raises(ValueError, match="valid JSON"):
        ClinicalTrialDataAgent(ae, llm=OllamaLLM(ae, client=client)).ask("x")


def slots(severity=None, side_effect=None, body_system=None, message=None):
    return json.dumps({"severity": severity, "side_effect": side_effect,
                       "body_system": body_system, "message": message})


@pytest.mark.parametrize("answer, expected", [
    (slots(side_effect="HEADACHE"), [("AETERM", "HEADACHE")]),
    (slots(body_system="CARDIAC DISORDERS"), [("AESOC", "CARDIAC DISORDERS")]),
    (slots("MILD"), [("AESEV", "MILD")]),
    (slots("MILD", side_effect="HEADACHE"),
     [("AESEV", "MILD"), ("AETERM", "HEADACHE")]),
    (slots("SEVERE", body_system="CARDIAC DISORDERS"),
     [("AESEV", "SEVERE"), ("AESOC", "CARDIAC DISORDERS")]),
])
def test_slots_become_conditions(answer, expected):
    conditions = json.loads(slots_to_conditions(answer))
    conditions = conditions if isinstance(conditions, list) else [conditions]
    assert [(c["target_column"], c["filter_value"]) for c in conditions] == expected


def test_slots_with_a_message_give_no_condition():
    answer = json.loads(slots_to_conditions(slots(message="Not in the data")))
    assert answer["target_column"] is None and answer["message"] == "Not in the data"


def test_side_effect_and_body_system_together_give_a_message(ae):
    both = slots(side_effect="HEADACHE", body_system="CARDIAC DISORDERS")
    client = FakeClient(both)
    result = ClinicalTrialDataAgent(ae, llm=OllamaLLM(ae, client=client)).ask("x")
    assert result["message"] and result["count"] is None


def test_ollama_value_not_in_data_gives_a_message(ae):
    client = FakeClient(slots(side_effect="NECK PAIN"))
    result = ClinicalTrialDataAgent(ae, llm=OllamaLLM(ae, client=client)).ask("x")
    assert result["message"] == UNKNOWN_WORD


def test_ollama_not_running_gives_a_clear_message(ae):
    client = FakeClient(error=ConnectionError("refused"))
    with pytest.raises(RuntimeError, match="Ollama is not running"):
        ClinicalTrialDataAgent(ae, llm=OllamaLLM(ae, client=client)).ask("x")


# Values that are not in the data

@pytest.mark.parametrize("answer", [
    '{"target_column": "AETERM", "filter_value": "NECK PAIN"}',
    '{"target_column": "AESEV", "filter_value": "TERRIBLE"}',
    '{"target_column": "AESOC", "filter_value": "BONES"}',
    '[{"target_column": "AESEV", "filter_value": "MILD"},'
    ' {"target_column": "AETERM", "filter_value": "NECK PAIN"}]',
])
def test_value_not_in_data_gives_a_message_not_zero(ae, answer):
    result = ClinicalTrialDataAgent(ae, llm=lambda question: answer).ask("x")
    assert result["message"] == UNKNOWN_WORD
    assert result["count"] is None and result["subjects"] is None


def test_two_real_values_are_counted_not_rejected(ae):
    # Both values exist in the data, so the check lets them through.
    answer = ('[{"target_column": "AESEV", "filter_value": "SEVERE"},'
              ' {"target_column": "AETERM", "filter_value": "NAUSEA"}]')
    result = ClinicalTrialDataAgent(ae, llm=lambda question: answer).ask("x")
    assert result["message"] is None
    assert result["count"] == filter_subjects(ae, "AETERM", "NAUSEA", "SEVERE")["count"]


# Follow-up questions from a clicked value (used by the teal app)

def test_follow_up_question_works_for_every_value(ae, agent):
    for column in ("AESEV", "AETERM", "AESOC"):
        for value in ae[column].dropna().unique():
            result = agent.ask(follow_up_question(ae, value))
            assert result["target_column"] == column, value
            assert result["filter_value"].lower() == value.lower(), value
            assert result["count"] == filter_subjects(ae, column, value)["count"]


def test_follow_up_question_ignores_other_values(ae):
    assert follow_up_question(ae, ae["USUBJID"].iloc[0]) is None
    assert follow_up_question(ae, "NOT IN THE DATA") is None


# A known value without an LLM (a click in the teal app)

def failing_llm(question):
    raise AssertionError("the LLM must not be used")


@pytest.mark.parametrize("column", ["AESEV", "AETERM", "AESOC"])
def test_ask_value_needs_no_llm_and_matches_the_data(ae, column):
    agent = ClinicalTrialDataAgent(ae, llm=failing_llm)
    for value in ae[column].dropna().unique():
        result = agent.ask_value(column, value)
        expected = filter_subjects(ae, column, value)
        assert result["filter"] == f"{column} = {value}"
        assert result["count"] == expected["count"]
        assert result["subjects"] == expected["subjects"]
        assert result["severity"] is None and result["message"] is None


def test_ask_value_has_the_same_result_as_ask(ae):
    agent = ClinicalTrialDataAgent(ae)  # the mock
    assert agent.ask_value("AETERM", "HEADACHE") == agent.ask("Who had headache?")


def test_ask_value_with_a_value_not_in_the_data_gives_a_message(ae):
    agent = ClinicalTrialDataAgent(ae, llm=failing_llm)
    assert agent.ask_value("AETERM", "NECK PAIN")["message"] == UNKNOWN_WORD


def test_find_column(ae):
    assert find_column(ae, "MILD") == "AESEV"
    assert find_column(ae, "HEADACHE") == "AETERM"
    assert find_column(ae, "CARDIAC DISORDERS") == "AESOC"
    assert find_column(ae, ae["USUBJID"].iloc[0]) is None


# Which Ollama models can be used (the teal app offers only these)

class ListClient:
    def __init__(self, names=None, error=None):
        self.names, self.error = names or [], error

    def list(self):
        if self.error:
            raise self.error
        return {"models": [{"model": name} for name in self.names]}


def test_available_models_are_listed_by_name():
    client = ListClient(["qwen3:8b", "phi4-mini:latest"])
    assert available_ollama_models(client) == ["phi4-mini:latest", "qwen3:8b"]


@pytest.mark.parametrize("error", [
    ConnectionError("refused"), TimeoutError("slow"), ValueError("odd answer"),
])
def test_no_ollama_gives_an_empty_list_not_an_error(error):
    assert available_ollama_models(ListClient(error=error)) == []


def test_agent_uses_the_chosen_ollama_model(ae):
    agent = ClinicalTrialDataAgent(ae, mode="ollama", model="qwen3:8b")
    assert agent.llm.model == "qwen3:8b"
    assert ClinicalTrialDataAgent(ae, mode="ollama").llm.model == OLLAMA_MODEL


def test_examples_have_severity_combinations_with_both_kinds(agent):
    combined = [agent.ask(question) for question in EXAMPLES]
    combined = [result for result in combined if result["severity"]]
    columns = {result["target_column"] for result in combined}
    assert len(combined) >= 6
    assert columns == {"AETERM", "AESOC"}
