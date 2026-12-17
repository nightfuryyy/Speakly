import json
import sys

devices = json.load(sys.stdin)["devices"]
for device in devices.get("com.apple.CoreSimulator.SimRuntime.iOS-26-5", []):
    if device["isAvailable"] and device["name"].startswith("iPhone"):
        print(device["udid"])
        break
else:
    sys.exit("No iPhone simulator for iOS 26.5. Review the runner image before changing the pin.")
