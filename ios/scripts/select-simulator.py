import json
import sys

runtime = sys.argv[1]
if runtime not in ("26-2", "26-5"):
    sys.exit("Expected a reviewed iOS runtime")
devices = json.load(sys.stdin)["devices"]
# simctl's enumeration order can vary between runner images. Pick the same
# viewport for build-for-testing and test-without-building on the pinned OS.
candidates = [device for device in devices.get("com.apple.CoreSimulator.SimRuntime.iOS-" + runtime, [])
              if device["isAvailable"] and device["name"].startswith("iPhone")]
if not candidates:
    sys.exit(f"No iPhone simulator for iOS {runtime.replace('-', '.')}. Review the runner image before changing the pin.")
preferred = {"iPhone 17 Pro": 0, "iPhone 17": 1, "iPhone 16 Pro": 2, "iPhone 16": 3}
# Use the standard viewport for this iOS 26.5 alternate-device probe.
device = min(candidates, key=lambda d: (preferred.get(d["name"], 4), d["name"], d["udid"]))
print(device["udid"])
