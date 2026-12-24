"""Verify one fresh offline launch before XCTest; never dump application output."""
from pathlib import Path
import os
import subprocess
import sys
import time
import uuid

BUNDLE = "com.nightfuryyy.speakly"


def smoke(device, product):
    slot = str(uuid.uuid4()).upper()
    started = time.monotonic()
    deadline = started + 240
    # Only GitHub-hosted jobs have a disposable device. Never uninstall a
    # learner's existing Simulator app from a local or self-hosted invocation.
    hosted = (os.environ.get("GITHUB_ACTIONS") == "true"
              and os.environ.get("RUNNER_ENVIRONMENT") == "github-hosted")

    def simctl(command, *args):
        try:
            return subprocess.run(
                ["xcrun", "simctl", command, device, *args], check=True, text=True,
                capture_output=True, timeout=max(1, deadline - time.monotonic())
            ).stdout.strip()
        except (subprocess.SubprocessError, OSError):
            sys.exit(f"::error::Simulator preflight failed at {command}")

    simctl("install", product)
    launched = False
    try:
        data = simctl("get_app_container", BUNDLE, "data")
        if not Path(data).is_absolute():
            sys.exit("::error::Simulator did not provide a data container")
        marker = Path(data) / "tmp" / ("speakly-ready-" + slot)
        # Same synthetic mode as XCTest. A unique fixture prevents stale success.
        simctl("launch", BUNDLE, "-uiTesting", "-preflightSmoke", "-fixtureRun", slot, "-denyMic")
        launched = True
        while time.monotonic() < deadline:
            if marker.is_file() and marker.read_bytes() == b"ready":
                print(f"Offline lesson ready after {time.monotonic() - started:.1f}s")
                return
            time.sleep(0.25)
        sys.exit("::error::Simulator did not open the offline lesson within 240s")
    finally:
        # Even a smoke timeout must clean up, with its own bounded deadline.
        deadline = time.monotonic() + 120
        try:
            if launched:
                simctl("terminate", BUNDLE)
        finally:
            if hosted:
                # XCTest installs the built app itself. Do not pass in the
                # smoke-only application's container and installation state.
                simctl("uninstall", BUNDLE)
                print("Removed disposable smoke installation")


if __name__ == "__main__":
    smoke(sys.argv[1], sys.argv[2])
