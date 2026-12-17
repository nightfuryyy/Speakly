#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GITHUB_SHA:?Missing commit}" "${GITHUB_RUN_NUMBER:?Missing run number}" "${RUNNER_TEMP:?Missing runner workspace}"
part="${1:-all}"
case "$part" in
    all|prepare|compile|simulator|package) ;;
    *) echo "Unknown CI phase"; exit 2 ;;
esac
if [[ "$part" == prepare || "$part" == all ]]; then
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
fi

if [[ "$part" == compile || "$part" == simulator || "$part" == all ]]; then
    device="$(xcrun simctl list devices available -j | python3 scripts/select-simulator.py "$SPEAKLY_SIM_RUNTIME")"
    common=(-project Speakly.xcodeproj -scheme Speakly -configuration Debug
            -destination "platform=iOS Simulator,arch=arm64,id=$device"
            -derivedDataPath "$RUNNER_TEMP/ui" SPEAKLY_SHA="$GITHUB_SHA")
fi

if [[ "$part" == compile || "$part" == all ]]; then
    xcodebuild "${common[@]}" build-for-testing -quiet
fi

if [[ "$part" == simulator || "$part" == all ]]; then
    status=0
    xcodebuild "${common[@]}" \
        -resultBundlePath "$RUNNER_TEMP/Speakly.xcresult" \
        -test-timeouts-enabled YES -default-test-execution-time-allowance 180 \
        -maximum-test-execution-time-allowance 240 -parallel-testing-enabled NO \
        test-without-building >"$RUNNER_TEMP/synthetic-simulator.log" 2>&1 || status=$?
    # Do not publish the test log, which can include full accessibility trees.
    python3 scripts/report-simulator.py "$RUNNER_TEMP/synthetic-simulator.log"
# A failing test usually returns status 65. Still summarize test identifiers
# from the local result bundle, without uploading logs, screenshots or audio.
if ! test -d "$RUNNER_TEMP/Speakly.xcresult"; then
    echo "::error::No simulator test result bundle"
    exit 1
fi
xcrun xcresulttool get test-results summary --path "$RUNNER_TEMP/Speakly.xcresult" | python3 -c '
import json, re, sys
summary = json.load(sys.stdin)
passed, failed = summary["passedTests"], summary["failedTests"]
print(f"Simulator tests: {passed} passed, {failed} failed")
for item in summary.get("testFailures", []):
    name = item.get("testIdentifierString") or item.get("testName") or ""
    if re.fullmatch(r"[A-Za-z0-9_./ ()+:-]{1,170}", name):
        print(f"::error::Failed simulator test: {name}")
if passed < 29 or failed or summary.get("skippedTests", 0):
    sys.exit("The full simulator suite must run successfully")
'
if (( status != 0 )); then exit "$status"; fi
fi

if [[ "$part" == package || "$part" == all ]]; then
    mkdir -p out
    bash scripts/package.sh A 0.1.0 "$((2 * GITHUB_RUN_NUMBER))"
    bash scripts/package.sh B 0.2.0 "$((2 * GITHUB_RUN_NUMBER + 1))"
    python3 scripts/verify-no-ui-fixtures.py out/*.ipa
fi
