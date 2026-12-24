"""Print the Python version, the Python path and the pandas version."""

import sys

import pandas as pd

print("Python version:", sys.version.split()[0])
print("Python path:", sys.executable)
print("pandas version:", pd.__version__)
