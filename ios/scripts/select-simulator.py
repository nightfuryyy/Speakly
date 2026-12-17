import json
import sys

runtime = sys.argv[1]
if runtime not in ("26-2", "26-5"):
    sys.exit("Expected a reviewed iOS runtime")
devices = json.load(sys.stdin)["devices"]
for device in devices.get("com.apple.CoreSimulator.SimRuntime.iOS-" + runtime, []):
    if device["isAvailable"] and device["name"].startswith("iPhone"):
        print(device["udid"])
        break
else:
    sys.exit(f"No iPhone simulator for iOS {runtime.replace('-', '.')}. Review the runner image before changing the pin.")
