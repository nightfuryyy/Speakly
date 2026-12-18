"""Exact Swift identity verification for the temporary Mac-only stress lane."""
from pathlib import Path
import re
import runpy
import sys

if len(sys.argv) != 2:
    sys.exit("Expected one Swift-core test log")
checker = runpy.run_path(str(Path(__file__).with_name("check-functional-coverage.py")))
expected = checker["inventory"]()[0]["U"]
with Path(sys.argv[1]).open(encoding="utf-8", errors="replace") as source:
    lines = [checker["ANSI"].sub("", line) for line in source]
try:
    checker["exact"](expected, checker["passed"](lines, "U"), "Mac Swift-core stress")
except ValueError as error:
    sys.exit(str(error))
counts = [int(match[1]) for line in lines if
          (match := re.search(r"\bTest run with (\d+) tests? in \d+ suites? passed\b", line))]
if counts != [len(expected)]:
    sys.exit("Mac Swift-core round did not report the exact successful test count")
print(f"Mac Swift-core stress: {len(expected)} passed, zero skips, exact identities; no Simulator evidence.")
