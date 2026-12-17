"""Stream allowlisted XCTest events only. Never publish test output or attachments."""
import json
import os
from pathlib import Path
import re
import sys

IOS = Path(__file__).resolve().parents[1]
MIN_TESTS = 29  # 27 UI + 2 playback at introduction; new cases also count.
CASE = re.compile(r"Test Case '?-?\[(?:\w+[.])?(\w+) (test\w+)\]'? "
                  r"(started|(?:passed|failed) \(([0-9]+(?:[.][0-9]+)?) seconds\))", re.ASCII)
PLAYBACK = re.compile(r"Test (\w+)\(\) (started|(?:passed|failed) after [0-9]+(?:[.][0-9]+)? seconds)", re.ASCII)
ERROR = re.compile(r"/(?:UITests|NativeTests)/([A-Za-z0-9_]+\.swift):(\d+)(?::\d+)?: error:")
CATEGORIES = ("XCTAssertTrue", "XCTAssertFalse", "XCTAssertNotEqual", "XCTAssertEqual", "XCTAssert",
              "Failed to tap", "No matches found", "Multiple matching", "Timed out", "not hittable",
              "Failed to synthesize", "Lost connection", "Failed to launch")


def catalog():
    # The fixture suite uses ordinary XCTest methods and Swift Testing functions.
    methods, files = set(), set()
    for folder in ("UITests", "NativeTests"):
        for path in (IOS / folder).rglob("*.swift"):
            source = path.read_text(encoding="utf-8")
            methods.update(re.findall(r"^\s*func (test\w+)\(", source, re.M | re.ASCII))
            methods.update(re.findall(r"@Test\s+func (\w+)\(", source, re.ASCII))
            files.add(path.name)
    return methods, files


def report(lines):
    print(lines)
    if path := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(path, "a", encoding="utf-8") as stream:
            print(lines, file=stream)


def summarize(log):
    methods, files = catalog()
    times = []
    for line in log:
        if error := ERROR.search(line):
            file, number = error.groups()
            if file in files:
                issue = next((x for x in CATEGORIES if x in line[error.end():]), "test failed")
                print(f"::error::XCTest {file}:{number}: {issue}")
        elif case := CASE.search(line):
            cls, name, outcome, seconds = case.groups()
            if name not in methods or cls + ".swift" not in files:
                continue
            if not seconds:
                print(f"XCTest {cls}.{name}: started")
            else:
                times.append((float(seconds), name))
                print(f"XCTest {cls}.{name}: {outcome}")
        elif native := PLAYBACK.search(line):
            name, outcome = native.groups()
            if name in methods:
                print(f"Swift Testing {name}: {outcome}")
    if times:
        rows = [f"- `{name}`: {seconds:.2f}s" for seconds, name in sorted(times, reverse=True)[:5]]
        report("### Longest UI cases (XCTest)\n" + "\n".join(rows))


def verify(summary):
    methods, _ = catalog()
    passed, failed, skipped = (summary["passedTests"], summary["failedTests"], summary.get("skippedTests", 0))
    if any(type(n) is not int or n < 0 for n in (passed, failed, skipped)):
        sys.exit("Invalid simulator result counts")
    report(f"### Simulator: {passed} passed, {failed} failed, {skipped} skipped")
    for item in summary.get("testFailures", []):
        identifier = item.get("testIdentifierString") or item.get("testName") or ""
        for match in re.findall(r"\w+", identifier, re.ASCII):
            if match in methods:
                print(f"::error::Failed simulator test: {match}")
                break
    if passed < max(MIN_TESTS, len(methods)) or failed or skipped or summary.get("expectedFailures", 0):
        sys.exit("The full simulator suite must run successfully")


if __name__ == "__main__":
    if sys.argv[1] == "--stream":
        sys.stdin.reconfigure(errors="replace")
        summarize(sys.stdin)
    elif sys.argv[1] == "--summary":
        verify(json.load(sys.stdin))
    else:
        with Path(sys.argv[1]).open(encoding="utf-8", errors="replace") as stream:
            summarize(stream)
