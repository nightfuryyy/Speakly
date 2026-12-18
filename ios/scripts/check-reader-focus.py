"""Temporary exact test-result verification for the reader diagnostic lane."""
from pathlib import Path
import re
import runpy
import sys

EXPECTED = {
    "previewDoesNotSaveOrDeleteTheSourceAndStaleWritesFail",
    "studyCancelsAStalledProviderWithoutBlockingTheLocalStore",
    "studyDeadlineCompletesWithoutWaitingForProviderAndDoesNotPublish",
    "studyPreviewKeepsOriginalAndRejectsSymbolicOrOversizedInput",
}

if sys.argv[1:] == ["--filter"]:
    print("|".join(sorted(EXPECTED)))
    sys.exit()
if len(sys.argv) != 2:
    sys.exit("Expected one Swift test log")
checker = runpy.run_path(str(Path(__file__).with_name("check-functional-coverage.py")))
with Path(sys.argv[1]).open(encoding="utf-8", errors="replace") as source:
    lines = [checker["ANSI"].sub("", line) for line in source]
try:
    checker["exact"](EXPECTED, checker["passed"](lines, "U"), "Focused reader tests")
except ValueError as error:
    sys.exit(str(error))
counts = [int(match[1]) for line in lines if
          (match := re.search(r"\bTest run with (\d+) tests? in \d+ suites? passed\b", line))]
if counts != [len(EXPECTED)]:
    sys.exit("Focused reader tests did not report exactly four successful executions")
print("Focused reader tests: 4 passed, all exact identities verified; no Simulator evidence.")
