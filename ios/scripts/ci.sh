#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GITHUB_SHA:?Missing commit}" "${GITHUB_RUN_NUMBER:?Missing run number}" "${RUNNER_TEMP:?Missing runner workspace}"
bash scripts/check-content.sh
lint="$RUNNER_TEMP/swift-format.log"
if ! xcrun swift-format lint --configuration .swift-format -r App Packages/SpeaklyKit/Sources Packages/SpeaklyKit/Tests NativeTests UITests > "$lint" 2>&1; then
    tail -n 20 "$lint"
    exit 1
fi
printf "Swift formatting diagnostics: %s\n" "$(wc -l < "$lint")"
head -n 8 "$lint"
xcrun swift test --package-path Packages/SpeaklyKit
bash scripts/check-review-contract.sh
xcodegen generate --spec project.yml
xcrun simctl list devices available
device="$(xcrun simctl list devices available -j | python3 scripts/select-simulator.py "$SPEAKLY_SIM_RUNTIME")"
xcodebuild -project Speakly.xcodeproj -scheme Speakly -configuration Debug \
    -destination "platform=iOS Simulator,arch=arm64,id=$device" -derivedDataPath "$RUNNER_TEMP/ui" \
    -resultBundlePath "$RUNNER_TEMP/Speakly.xcresult" \
    -parallel-testing-enabled NO SPEAKLY_SHA="$GITHUB_SHA" test -quiet
xcrun xcresulttool get test-results summary --path "$RUNNER_TEMP/Speakly.xcresult" | python3 -c '
import json, sys
summary = json.load(sys.stdin)
passed, failed = summary["passedTests"], summary["failedTests"]
print(f"Simulator tests: {passed} passed, {failed} failed")
if passed < 16 or failed or summary.get("skippedTests", 0):
    sys.exit("The full simulator suite must run successfully")
'
mkdir -p out
bash scripts/package.sh A 0.1.0 "$((2 * GITHUB_RUN_NUMBER))"
bash scripts/package.sh B 0.2.0 "$((2 * GITHUB_RUN_NUMBER + 1))"
