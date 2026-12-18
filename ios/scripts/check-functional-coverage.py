"""Validate explicit inventory links and exact per-method evidence, never product parity."""
from collections import Counter
from datetime import datetime, timezone
import os
from pathlib import Path
import re
import sys

IOS = Path(__file__).resolve().parents[1]
DOC = IOS.parent / "docs/ios"
PKG = IOS / "Packages/SpeaklyKit"
IDS = {f"{prefix}{i:02}" for prefix, last in (("W", 34), ("C", 27), ("G", 9), ("N", 8))
       for i in range(1, last + 1)}
MODES = {"PARTIAL", "STATIC", "CONTRACT", "DEVICE", "SERVICE", "NOT_BUILT"}
SWIFT = re.compile(r"^\s*(?:@MainActor\s+)?@Test(?:\([^)]*\))?\s+(?:@MainActor\s+)?func\s+(\w+)\(", re.M | re.ASCII)
XCT = re.compile(r"^\s*func\s+(test\w+)\(", re.M | re.ASCII)
UNIT_RESULT = re.compile(r"\bTest (\w+)\(\) (passed|failed|skipped) after ", re.ASCII)
SIM_RESULT = re.compile(r"^(?:XCTest (\w+)\.|Swift Testing )(\w+): (passed|failed|skipped)\b", re.ASCII)
ANSI = re.compile(r"\x1b\[[\d;]*m")


def check(ok, message):
    if not ok:
        raise ValueError(message)


def unique(items, group):
    counts = Counter(items)
    check(counts and max(counts.values()) == 1, f"{group}: missing or duplicate names")
    return set(counts)


def exact(expected, actual, group):
    # Only names in the checked-in inventory are safe in a public diagnostic;
    # never echo an unexpected log line or an unknown external identifier.
    missing = sorted(expected - actual)
    check(expected == actual, f"{group}: missing {len(missing)} ({', '.join(missing[:12])}); "
                              f"unexpected {len(actual - expected)}")


def inventory():
    files = unique([p.stem for folder in (IOS / "App", PKG / "Sources")
                    for p in folder.rglob("*") if p.suffix in (".swift", ".c")], "app source")
    methods = {"U": [], "S": []}
    cases = {}
    for folder, lane, pattern in ((PKG / "Tests", "U", SWIFT), (IOS / "NativeTests", "S", SWIFT),
                                  (IOS / "UITests", "S", XCT)):
        for path in folder.rglob("*.swift"):
            text = path.read_text(encoding="utf-8")
            names = pattern.findall(text)
            if pattern is SWIFT:
                check(len(names) == len(re.findall(r"(?m)^\s*(?:@MainActor\s+)?@Test\b", text)),
                      f"Unrecognized Swift test: {path.stem}")
            elif names:
                check(re.search(r"\bclass\s+" + re.escape(path.stem) + r"\s*:\s*XCTestCase", text),
                      f"Ambiguous XCTest owner: {path.stem}")
            methods[lane].extend(names)
            if lane == "S":
                for name in names:
                    cases[name] = path.stem + "." + name if pattern is XCT else name
    return {"Mã": files, **{k: unique(v, k) for k, v in methods.items()}}, cases


def entries(path, requirements, expected):
    source = path.read_text(encoding="utf-8")
    declared = re.findall(r"^\| ([WCGN]\d\d) \| .* \| ([USDE ]+) \|$", requirements.read_text(encoding="utf-8"), re.M)
    exact(IDS, unique([key for key, _ in declared], "specification"), "specification")
    requirements_by_id = dict(declared)
    rows = {}
    linked = {group: set() for group in expected}
    for part in re.split(r"(?m)^### ", source)[1:]:
        lines = part.strip().splitlines()
        key = lines[0].partition(" · ")[0]
        check(len(lines) == 6 and key in IDS and key not in rows, "Invalid or duplicate mapping heading")
        mode, _, scope = lines[2].removeprefix("- ").partition(": ")
        check(mode in MODES and len(scope) >= 15, f"{key}: describe bounded behavior and remaining checks")
        row = {"mode": mode}
        for group, line in zip(("Mã", "U", "S"), lines[3:]):
            header = "- " + group + ": "
            check(line.startswith(header), f"{key}: missing {group}")
            content = line[len(header):]
            names = set()
            if content != "—":
                check(re.fullmatch(r"\x60\w+\x60(?:, \x60\w+\x60)*", content, re.ASCII), f"{key}: invalid {group}")
                names = unique(re.findall(r"\x60(\w+)\x60", content, re.ASCII), key + " " + group)
            linked[group].update(names)
            row[group] = names
        if mode in ("PARTIAL", "CONTRACT"):
            check(row["Mã"] and (row["U"] or row["S"]), f"{key}: code without named checks")
        if mode == "PARTIAL":
            # Only the automatable lanes declared for this implemented scope.
            # A green helper elsewhere cannot replace the direct scenario.
            for lane in ("U", "S"):
                if lane in requirements_by_id[key].split():
                    check(row[lane], f"{key}: missing required {lane} method for partial feature")
        rows[key] = row
    exact(IDS, set(rows), "mapped IDs")
    for group, names in expected.items():
        exact(names, linked[group], group)
    return rows, requirements_by_id


def passed(lines, lane):
    names = []
    for line in lines:
        match = (UNIT_RESULT if lane == "U" else SIM_RESULT).search(ANSI.sub("", line))
        if match:
            check(match.group(match.lastindex) == "passed", f"{lane}: failure/skip, not a complete pass")
            if lane == "U":
                names.append(match[1])
            else:
                names.append((match[1] + "." if match[1] else "") + match[2])
    return unique(names, lane + " execution")


def verify(core, simulator, expected, cases):
    exact(expected["U"], passed(core, "U"), "Swift execution")
    exact(set(cases.values()), passed(simulator, "S"), "Simulator execution")


def publish(rows, requirements, expected):
    sha = os.environ.get("GITHUB_SHA", "")
    check(re.fullmatch(r"[0-9a-f]{40}", sha), "Expected exact merge or checkout SHA")
    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    message = [
        "### iOS · full automated execution only",
        f"{sha} · {now} · {len(expected['U'])} Swift + {len(expected['S'])} Simulator case identities verified.",
        "Counts are distinct methods per requirement, not feature passes. Methods may support multiple rows.",
        "A dash means no direct automated case. D (real device) and E (service) remain external.",
        "No signing, provider, microphone, accessibility or complete parity claim.",
        "", "| ID | Scope | Swift | Simulator | Outside CI |", "|---|---|---:|---:|---|",
    ]
    for key, row in rows.items():
        external = " ".join(x for x in requirements[key].split() if x in ("D", "E"))
        message.append(f"| {key} | {row['mode']} | {len(row['U']) or '—'} | {len(row['S']) or '—'} | {external or '—'} |")
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with Path(os.environ["GITHUB_STEP_SUMMARY"]).open("a", encoding="utf-8") as stream:
            print("\n".join(message), file=stream)
    print(message[1])


def main():
    expected, cases = inventory()
    rows, requirements = entries(DOC / "test-coverage.md", DOC / "parity-acceptance.md", expected)
    print(f"Trace links only: {len(rows)} IDs, {len(expected['Mã'])} source files, "
          f"{len(expected['U'])} Swift and {len(expected['S'])} Simulator methods.")
    if len(sys.argv) == 1:
        return
    check(sys.argv[1:] == ["--full"], "Unknown coverage command")
    folder = Path(os.environ["RUNNER_TEMP"])
    with (folder / "speakly-core.log").open(encoding="utf-8", errors="replace") as core, \
            (folder / "speakly-simulator.log").open(encoding="utf-8", errors="replace") as simulator:
        verify(core, simulator, expected, cases)
    publish(rows, requirements, expected)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, KeyError) as error:
        sys.exit(str(error) if isinstance(error, ValueError) else "Missing coverage input")
