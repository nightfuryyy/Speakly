"""Emit only XCTest identifiers, line locations and failure categories."""
from pathlib import Path
import re
import sys


def summarize(log):
    cases = re.compile(r"Test Case .{1,12}\[([A-Za-z0-9_]+[.])?(\w+) (\w+)\]. (passed|failed) \(([0-9.]+) seconds\)")
    errors = re.compile(r"/(?:UITests|NativeTests)/([A-Za-z0-9_]+\.swift):(\d+)(?::\d+)?: error:")
    labels = ("XCTAssertTrue", "XCTAssertFalse", "XCTAssertNotEqual", "XCTAssertEqual", "XCTAssert",
              "Failed to tap", "No matches found", "Multiple matching", "Timed out", "not hittable",
              "Failed to synthesize", "Lost connection", "Failed to launch")
    for line in log:
        if error := errors.search(line):
            location = ":".join(error.groups())
            issue = next((x for x in labels if x in line[error.end():]), "test failed")
            print(f"XCTest error: {location}: {issue}")
        elif case := cases.search(line):
            _, cls, name, outcome, seconds = case.groups()
            print(f"XCTest {cls}.{name}: {outcome} ({seconds}s)")


if __name__ == "__main__":
    with Path(sys.argv[1]).open(encoding="utf-8", errors="replace") as stream:
        summarize(stream)
