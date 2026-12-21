#!/usr/bin/env python3
"""Turn compiler errors and failed Swift tests in a log into GitHub annotations.

Job logs need a GitHub sign-in; annotations do not. Prints at most 10 lines and never fails.
Usage: annotate-swift.py <log> [<repository root>]
"""
import re
import sys
from pathlib import Path

root = Path(sys.argv[2] if len(sys.argv) > 2 else Path(__file__).resolve().parents[2]).resolve()
compiler = re.compile(r"^(/[^:]+):(\d+):(\d+): error: (.*)$")
# Swift Testing: "... Test name() recorded an issue at File.swift:12:5: Expectation failed: ..."
issue = re.compile(r"Test (\S+) recorded an issue at ([\w+-]+\.swift):(\d+):(\d+): (.*)$")
index = {}


def locate(name):
    if not index:
        for path in (root / "ios").rglob("*.swift"):
            index.setdefault(path.name, path.relative_to(root).as_posix())
    return index.get(name, name)


def clean(text):
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")[:400]


seen = set()
try:
    lines = open(sys.argv[1], errors="replace")
except OSError:
    sys.exit(0)
for line in lines:
    line = line.rstrip()
    if m := compiler.match(line):
        path = Path(m[1])
        shown = path.relative_to(root).as_posix() if path.is_relative_to(root) else m[1]
        key, text = (shown, m[2], m[3]), clean(m[4])
    elif m := issue.search(line):
        key, text = (locate(m[2]), m[3], m[4]), clean(f"{m[1]}: {m[5]}")
    else:
        continue
    if key in seen:
        continue
    seen.add(key)
    print(f"::error file={key[0]},line={key[1]},col={key[2]}::{text}")
    if len(seen) >= 10:
        break
