"""Save all words that the mock LLM knows in word_list.csv."""

from pathlib import Path

import pandas as pd

from clinical_trial_agent import (
    EVERYDAY_WORDS,
    GENERAL_WORDS,
    MockLLM,
    load_data,
)

OUTPUT_FILE = Path(__file__).resolve().parent / "word_list.csv"


def make_word_list(ae):
    """Return a table with word, column, value and source."""
    mock = MockLLM(ae)
    rows = []
    for word, (column, value) in [*mock.names.items(), *mock.words.items()]:
        source = "by hand" if word in EVERYDAY_WORDS else "data"
        rows.append((word, column, value, source))
    # General words show only the column, so the value is empty.
    for word, column in GENERAL_WORDS.items():
        rows.append((word, column, "", "by hand"))

    table = pd.DataFrame(rows, columns=["word", "column", "value", "source"])
    return table.drop_duplicates().sort_values(["column", "value", "word"])


if __name__ == "__main__":
    words = make_word_list(load_data())
    words.to_csv(OUTPUT_FILE, index=False)
    print(len(words), "words saved in", OUTPUT_FILE.name)
