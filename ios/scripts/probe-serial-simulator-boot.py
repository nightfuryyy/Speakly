"""Probe only: boot the existing selected iOS 26.5 device before building."""
import json
from pathlib import Path
import re
import subprocess
import sys
import time
from uuid import UUID


RUNTIME = "26-5"
RUNTIME_KEY = "com.apple.CoreSimulator.SimRuntime.iOS-" + RUNTIME
SELECTOR = Path(__file__).with_name("select-simulator.py")
BOOT_TIMEOUT = 360
STATES = {"Shutdown", "Booting", "Booted", "Shutting Down", "Creating"}
PHASES = (
    ("launchd", "launchd"),
    ("backboard", "BackBoard"),
    ("springboard", "SpringBoard"),
    ("data migrat", "data migration"),
    ("system app", "system apps"),
    ("finished", "finished"),
)


def inventory():
    result = subprocess.run(
        ["xcrun", "simctl", "list", "devices", "available", "-j"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        text=True, check=True, timeout=20,
    )
    return result.stdout, json.loads(result.stdout)["devices"][RUNTIME_KEY]


def selected_entry(devices, identifier):
    entries = [d for d in devices if d.get("udid") == identifier and d.get("isAvailable")]
    if len(entries) != 1:
        raise ValueError("Simulator selection does not identify a unique available device")
    return entries[0]


def label(state):
    return state if state in STATES else "unknown"


def observed_state(identifier):
    try:
        return label(selected_entry(inventory()[1], identifier).get("state"))
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        return "unavailable"


def report_phases(raw):
    # The source can contain runner paths or handles. Publish only fixed labels;
    # an unrecognized phase is not proof of successful boot.
    if isinstance(raw, bytes):
        raw = raw.decode(errors="replace")
    last = None
    for line in (raw or "").lower().splitlines():
        if not line.lstrip().startswith(("waiting ", "finished", "booting ")):
            continue
        stage = next((standalone for term, standalone in PHASES if term in line), None)
        if stage and stage != last:
            print(f"Boot phase: {stage}", flush=True)
            last = stage
    if last is None:
        print("No recognized boot phase in Simulator output", flush=True)


def probe():
    raw, devices = inventory()
    result = subprocess.run(
        [sys.executable, str(SELECTOR), RUNTIME], input=raw, text=True,
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=True, timeout=10,
    )
    identifier = result.stdout.strip()
    UUID(identifier)
    item = selected_entry(devices, identifier)
    name = item.get("name", "")
    if not re.fullmatch(r"iPhone (?:[0-9]{1,2}e?(?: Pro(?: Max)?| Plus)?|Air)", name):
        name = "an unlisted iPhone"
    state = label(item.get("state"))
    print(f"Selected {name}, iOS 26.5; initial state: {state}", flush=True)
    if state != "Shutdown":
        sys.exit("::error::Probe did not start with a cold Simulator")

    start = time.monotonic()
    try:
        outcome = subprocess.run(
            ["xcrun", "simctl", "bootstatus", identifier, "-b"],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            check=False, timeout=BOOT_TIMEOUT,
        )
    except subprocess.TimeoutExpired as error:
        report_phases(error.stdout)
        print(f"Simulator state after boot timeout: {observed_state(identifier)}", flush=True)
        sys.exit(f"::error::Serial simulator boot timed out after {BOOT_TIMEOUT}s")

    report_phases(outcome.stdout)
    state = observed_state(identifier)
    print(f"Simulator state after bootstatus: {state}", flush=True)
    if outcome.returncode != 0 or state != "Booted":
        sys.exit("::error::Serial simulator boot did not reach a verified running state")
    print(f"Serial simulator cold boot verified in {time.monotonic() - start:.1f}s", flush=True)


if __name__ == "__main__":
    try:
        probe()
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        sys.exit("::error::Could not verify an available iOS 26.5 Simulator for the probe")
