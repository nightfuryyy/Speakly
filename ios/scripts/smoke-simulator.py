"""Verify one fresh offline launch before XCTest; never dump application output."""
from pathlib import Path
import subprocess
import sys
import time
import uuid

BUNDLE = "com.nightfuryyy.speakly"


def smoke(device, product):
    slot = str(uuid.uuid4()).upper()
    started = time.monotonic()
    deadline = started + 240

    def simctl(command, *args):
        try:
            return subprocess.run(
                ["xcrun", "simctl", command, device, *args], check=True, text=True,
                capture_output=True, timeout=max(1, deadline - time.monotonic())
            ).stdout.strip()
        except (subprocess.SubprocessError, OSError):
            sys.exit(f"::error::Simulator preflight failed at {command}")

    simctl("install", product)
    data = simctl("get_app_container", BUNDLE, "data")
    if not Path(data).is_absolute():
        sys.exit("::error::Simulator did not provide a data container")
    marker = Path(data) / "tmp" / ("speakly-ready-" + slot)
    # Same synthetic mode as XCTest. A unique fixture prevents stale success.
    simctl("launch", BUNDLE, "-uiTesting", "-preflightSmoke", "-fixtureRun", slot, "-denyMic")
    try:
        while time.monotonic() < deadline:
            if marker.is_file() and marker.read_bytes() == b"ready":
                print(f"Offline lesson ready after {time.monotonic() - started:.1f}s")
                return
            time.sleep(0.25)
        sys.exit("::error::Simulator did not open the offline lesson within 240s")
    finally:
        simctl("terminate", BUNDLE)


if __name__ == "__main__":
    smoke(sys.argv[1], sys.argv[2])
