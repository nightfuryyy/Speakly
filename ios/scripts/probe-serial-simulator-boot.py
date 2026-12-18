"""Probe only: verify serial iPhone 17 Pro boot on iOS 26.5 before building."""
import json
from pathlib import Path
import subprocess
import sys
import time
from uuid import UUID


RUNTIME = "26-5"
RUNTIME_KEY = "com.apple.CoreSimulator.SimRuntime.iOS-" + RUNTIME
SELECTOR = Path(__file__).with_name("select-simulator.py")
BOOT_TIMEOUT = 360
REQUIRED_MODEL = "iPhone 17 Pro"
STATES = {"Shutdown", "Booting", "Booted", "Shutting Down", "Creating"}
PHASES = (
    ("launchd", "launchd"),
    ("backboard", "BackBoard"),
    ("springboard", "SpringBoard"),
    ("data migrat", "data migration"),
    ("system app", "system apps"),
    ("finished", "finished"),
)


def inventory(timeout):
    result = subprocess.run(
        ["xcrun", "simctl", "list", "devices", "available", "-j"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        text=True, check=True, timeout=timeout,
    )
    return result.stdout, json.loads(result.stdout)["devices"][RUNTIME_KEY]


def selected_entry(devices, identifier):
    entries = [d for d in devices if d.get("udid") == identifier and d.get("isAvailable")]
    if len(entries) != 1:
        raise ValueError("Simulator selection does not identify a unique available device")
    return entries[0]


def label(state):
    return state if state in STATES else "unknown"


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
    start = time.monotonic()
    deadline = start + BOOT_TIMEOUT

    def remaining():
        left = deadline - time.monotonic()
        if left <= 0:
            sys.exit(f"::error::Simulator probe exhausted its {BOOT_TIMEOUT}s overall budget")
        return left

    raw, devices = inventory(timeout=min(20, remaining()))
    result = subprocess.run(
        [sys.executable, str(SELECTOR), RUNTIME], input=raw, text=True,
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=True,
        timeout=min(10, remaining()),
    )
    identifier = result.stdout.strip()
    UUID(identifier)
    item = selected_entry(devices, identifier)
    if item.get("name") != REQUIRED_MODEL:
        sys.exit("::error::Probe did not select the required iPhone 17 Pro on iOS 26.5")
    state = label(item.get("state"))
    print(f"Selected {REQUIRED_MODEL}, iOS 26.5; initial state: {state}", flush=True)
    if state != "Shutdown":
        sys.exit("::error::Probe did not start with a cold Simulator")

    boot_started = time.monotonic()
    try:
        outcome = subprocess.run(
            ["xcrun", "simctl", "bootstatus", identifier, "-b"],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            check=False, timeout=remaining(),
        )
    except subprocess.TimeoutExpired as error:
        report_phases(error.stdout)
        sys.exit(f"::error::Serial bootstatus did not return in the {BOOT_TIMEOUT}s overall budget")

    report_phases(outcome.stdout)
    print(f"Serial bootstatus exit code: {outcome.returncode}; elapsed {time.monotonic() - boot_started:.1f}s", flush=True)
    if outcome.returncode != 0:
        sys.exit("::error::Serial bootstatus reported failure; readiness was not accepted")

    # No additional deadline or second boot. A single inventory read uses
    # only the remaining budget; do not accept a bootstatus message alone.
    try:
        state = label(selected_entry(inventory(timeout=remaining())[1], identifier).get("state"))
    except subprocess.TimeoutExpired:
        sys.exit(f"::error::Post-boot Simulator inventory did not respond in the {BOOT_TIMEOUT}s overall budget")
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        sys.exit("::error::Post-boot Simulator inventory could not be verified")

    print(f"Simulator state after bootstatus: {state}", flush=True)
    if state != "Booted":
        sys.exit("::error::Serial simulator boot did not reach a verified running state")
    print(f"Serial simulator cold boot verified in {time.monotonic() - start:.1f}s", flush=True)


if __name__ == "__main__":
    try:
        probe()
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        sys.exit("::error::Could not verify an available iOS 26.5 Simulator for the probe")
