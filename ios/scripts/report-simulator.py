"""Stream allowlisted XCTest events only. Never publish test output or attachments."""
import json
import os
from pathlib import Path
import re
import sys

IOS = Path(__file__).resolve().parents[1]
MIN_TESTS = 30  # 28 UI + 2 playback at minimum; new cases also count.
CASE = re.compile(r"Test Case '?-?\[(?:\w+[.])?(\w+) (test\w+)\]'? "
                  r"(started|(?:passed|failed) \(([0-9]+(?:[.][0-9]+)?) seconds\))", re.ASCII)
PLAYBACK = re.compile(r"Test (\w+)\(\) (started|(?:passed|failed) after [0-9]+(?:[.][0-9]+)? seconds)", re.ASCII)
ERROR = re.compile(r"/(?:UITests|NativeTests)/([A-Za-z0-9_]+\.swift):(\d+)(?::\d+)?: error:")
CATEGORIES = ("XCTAssertTrue", "XCTAssertFalse", "XCTAssertNotEqual", "XCTAssertEqual", "XCTAssert",
              "Failed to tap", "No matches found", "Multiple matching", "Timed out", "Target missing", "Target not hittable", "Target not visible",
              "not hittable",
              "Failed to synthesize", "Lost connection", "Failed to launch")
# Fixed labels only: never print XCTest's raw failure details or paths.
STARTUP_PHASES = (("automation session", "automation session"),
                  ("accessibility", "accessibility handshake"),
                  ("to idle", "application idle"),
                  ("foreground", "foreground activation"),
                  ("open application", "application launch"),
                  ("failed to launch", "application launch"))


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


def focus_plan():
    # This signal never turns the default workflow green. Only a diagnostic
    # job can call it. Any new method not present in this pass/failure history is
    # included automatically, not silently marked as a previous pass.
    marker = IOS / "ci-focused.json"
    if marker.is_symlink() or not marker.is_file() or marker.stat().st_size > 65536:
        sys.exit("Missing or invalid temporary diagnostic manifest")
    data = json.loads(marker.read_text(encoding="utf-8"))
    if (set(data) != {"commit", "run", "passed", "failed"}
            or not re.fullmatch("[a-f0-9]{40}", str(data["commit"]))
            or type(data["run"]) is not int or data["run"] <= 0):
        sys.exit("Invalid diagnostic source")
    classes = {}
    for path in (IOS / "UITests").glob("*.swift"):
        for method in re.findall(r"^\s*func (test\w+)\(", path.read_text(encoding="utf-8"), re.M | re.ASCII):
            if method in classes or not re.fullmatch(r"[A-Za-z0-9_]+", path.stem):
                sys.exit("Ambiguous diagnostic test identity")
            classes[method] = path.stem
    methods, _ = catalog()
    if len(methods) < MIN_TESTS:
        sys.exit("The complete test catalog must be present")
    supported = {classes.get(name, "SpeaklyPlaybackTests") + "/" + name for name in methods}
    for key in ("passed", "failed"):
        items = data[key]
        if (not isinstance(items, list) or not all(isinstance(x, str) and x in supported for x in items)
                or len(set(items)) != len(items)):
            sys.exit("Unknown or duplicated diagnostic selector")
    passed, failed = (set(data[k]) for k in ("passed", "failed"))
    if passed & failed or len(passed | failed) < 29:
        sys.exit("Inconsistent reference run; provide a complete baseline")
    added = supported - (passed | failed)
    selected = failed | added
    # Never expand an unverified playback test into a rerun of verified
    # ones: this temporary runner only supports the intact playback target.
    native = {name for name in supported if name.startswith("SpeaklyPlaybackTests/")}
    if selected & native and passed & native:
        sys.exit("Partial playback target would repeat a verified pass; use exact selectors")
    if not selected or selected == supported:
        sys.exit("Remove the diagnostic manifest and run the complete suite")
    return data, selected, added


def focus_report():
    data, selected, added = focus_plan()
    report("### Focused diagnostics only, not the full Simulator gate\n"
           f"Cumulative history through run {data['run']} at {data['commit'][:12]}. "
           f"Selected {len(selected)}; previous failures {len(data['failed'])}; "
           f"new {len(added)}. No packages.\n"
           + "\n".join(f"- `{name}`" for name in sorted(selected)))


def focus_selectors():
    _, selected, _ = focus_plan()
    options = {"SpeaklyPlaybackTests" if name.startswith("SpeaklyPlaybackTests/") else "SpeaklyUITests/" + name
               for name in selected}
    for option in sorted(options):
        print("-only-testing:" + option)


# Only fixed milestones from the synthetic multi-import case can be printed.
# They diagnose a runner reset without exposing an accessibility tree or text;
# none is ever counted as a completed test.
DOCUMENT_STAGES = {"SPEAKLY_W16:" + name for name in
                   ("cancelled", "denied", "temporary", "filtered", "completed", "empty")}


# Opt-in literal milestones from synthetic regressions. Never print captured
# values, arbitrary hints, paths, request content, accessibility trees or raw errors.
PARITY_STAGES = {"SPEAKLY_PARITY:" + phase for phase in (
    "media-selected", "media-saved", "media-restored", "media-rejected", "media-closed",
    "interview-preview", "interview-start", "interview-review", "interview-followup",
    "review-created", "review-saved", "review-restored", "review-confirmed", "review-absent",
    "interview-answer-ready", "interview-review-tap", "interview-review-consent", "interview-review-sent",
    "media-both-saved", "media-restart-begin", "media-terminated", "media-cold-launched", "media-library-loaded",
    "media-search-submitted", "media-hits", "media-restored-a", "media-restored-b", "media-audio-ready",
    "media-subtitles-ready", "media-due-source", "media-due-wrong", "media-due-cold", "media-due-counted",
    "media-due-cue", "media-due-correct", "media-due-cleared",
    "media-due-input", "media-due-draft", "media-due-submitted", "media-due-scored", "media-due-persisted",
)}


def summarize(log, *, focused=False):
    methods, files = catalog()
    times = []
    finished = []
    for line in log:
        if line.strip() in DOCUMENT_STAGES or line.strip() in PARITY_STAGES:
            print(line.strip())
        elif error := ERROR.search(line):
            file, number = error.groups()
            if file in files:
                message = line[error.end():]
                issue = next((x for x in CATEGORIES if x in message), "test failed")
                if issue in ("Timed out", "Failed to launch"):
                    stage = next((name for term, name in STARTUP_PHASES if term in message.lower()), "")
                    if stage:
                        issue += " (" + stage + ")"
                print(f"::error::XCTest {file}:{number}: {issue}")
        elif case := CASE.search(line):
            cls, name, outcome, seconds = case.groups()
            if name not in methods or cls + ".swift" not in files:
                continue
            if not seconds:
                print(f"XCTest {cls}.{name}: started")
            else:
                finished.append((cls + "/" + name, outcome.startswith("passed")))
                times.append((float(seconds), name))
                print(f"XCTest {cls}.{name}: {outcome}")
        elif native := PLAYBACK.search(line):
            name, outcome = native.groups()
            if name in methods:
                if outcome != "started":
                    finished.append(("SpeaklyPlaybackTests/" + name, outcome.startswith("passed")))
                print(f"Swift Testing {name}: {outcome}")
    if times:
        rows = [f"- `{name}`: {seconds:.2f}s" for seconds, name in sorted(times, reverse=True)[:5]]
        report("### Longest UI cases (XCTest)\n" + "\n".join(rows))


    if focused:
        _, expected, _ = focus_plan()
        if sorted(finished) != [(name, True) for name in sorted(expected)]:
            sys.exit("Diagnostic run did not pass exactly the requested identities once")


def verify(summary, *, focused=False):
    methods, _ = catalog()
    passed, failed, skipped = (summary["passedTests"], summary["failedTests"], summary.get("skippedTests", 0))
    if any(type(n) is not int or n < 0 for n in (passed, failed, skipped)):
        sys.exit("Invalid simulator result counts")
    scope = "Focused diagnostics only" if focused else "Simulator"
    report(f"### {scope}: {passed} passed, {failed} failed, {skipped} skipped")
    for item in summary.get("testFailures", []):
        identifier = item.get("testIdentifierString") or item.get("testName") or ""
        for match in re.findall(r"\w+", identifier, re.ASCII):
            if match in methods:
                detail = str(item.get("failureText") or item.get("message") or "").lower()
                timeout = any(term in detail for term in ("execution time allowance", "maximum duration",
                                                           "execution time limit", "execution timeout"))
                reason = " (case time allowance)" if timeout else ""
                print(f"::error::Failed simulator test: {match}{reason}")
                # Synthetic-fixture assertion text only, to tell which wait or check failed.
                if detail and not timeout:
                    print(f"::error::{match}: {detail[:300]}")
                break
    if focused:
        _, expected, _ = focus_plan()
        complete = passed == len(expected)
    else:
        complete = passed >= max(MIN_TESTS, len(methods))
    if not complete or failed or skipped or summary.get("expectedFailures", 0):
        sys.exit("The requested simulator scope must run successfully")


if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "--focus-plan":
        focus_report()
    elif mode == "--focus-selectors":
        focus_selectors()
    elif mode in ("--stream", "--focus-stream"):
        sys.stdin.reconfigure(errors="replace")
        summarize(sys.stdin, focused=mode == "--focus-stream")
    elif mode in ("--summary", "--focus-summary"):
        verify(json.load(sys.stdin), focused=mode == "--focus-summary")
    else:
        with Path(mode).open(encoding="utf-8", errors="replace") as stream:
            summarize(stream)
