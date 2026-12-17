#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GITHUB_SHA:?Missing commit}" "${GITHUB_RUN_NUMBER:?Missing run number}" "${RUNNER_TEMP:?Missing runner workspace}"
part="${1:-all}"
case "$part" in
    all|prepare|compile|smoke|simulator|package) ;;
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
fi

if [[ "$part" == compile || "$part" == smoke || "$part" == simulator || "$part" == all ]]; then
    device="$(xcrun simctl list devices available -j | python3 scripts/select-simulator.py "$SPEAKLY_SIM_RUNTIME")"
    common=(-project Speakly.xcodeproj -scheme Speakly -configuration Debug
            -destination "platform=iOS Simulator,arch=arm64,id=$device"
            -derivedDataPath "$RUNNER_TEMP/ui" SPEAKLY_SHA="$GITHUB_SHA")
fi

if [[ "$part" == compile || "$part" == all ]]; then
    # Overlap a cold simulator boot with the existing ~1 min compile.
    # bootstatus -b is also safe for an already booted device.
    began=$SECONDS
    python3 - "$device" >"$RUNNER_TEMP/speakly-boot.log" 2>&1 <<'PYTHON' &
import subprocess, sys
subprocess.run(["xcrun", "simctl", "bootstatus", sys.argv[1], "-b"], check=True, timeout=360)
PYTHON
    boot=$!
    build=0
    xcodebuild "${common[@]}" build-for-testing -quiet || build=$?
    if ! wait "$boot"; then
        echo "::error::Simulator failed to boot on the pinned iOS runtime"
        exit 1
    fi
    if (( build != 0 )); then exit "$build"; fi
    echo "Compile and boot: $(( SECONDS - began ))s"
fi

if [[ "$part" == smoke || "$part" == all ]]; then
    python3 scripts/smoke-simulator.py "$device" "$RUNNER_TEMP/ui/Build/Products/Debug-iphonesimulator/Speakly.app"
fi

if [[ "$part" == simulator || "$part" == all ]]; then
    status=0
    began=$SECONDS
    xcodebuild "${common[@]}" \
        -resultBundlePath "$RUNNER_TEMP/Speakly.xcresult" \
        -test-timeouts-enabled YES -default-test-execution-time-allowance 180 \
        -maximum-test-execution-time-allowance 240 -parallel-testing-enabled NO \
        test-without-building 2>&1 | python3 -u scripts/report-simulator.py --stream || status=$?
    echo "Simulator execution: $(( SECONDS - began ))s"
    # pipefail preserves the xcodebuild result. No raw logs, screenshots,
    # accessibility trees, xcresult or media leave the ephemeral runner.
    result="$RUNNER_TEMP/Speakly.xcresult"
    if [[ ! -d "$result" ]]; then
        echo "::error::No simulator test result bundle"
        exit 1
    fi
    verify=0
    xcrun xcresulttool get test-results summary --path "$result" |
        python3 scripts/report-simulator.py --summary || verify=$?
    if (( status != 0 )); then exit "$status"; fi
    if (( verify != 0 )); then exit "$verify"; fi
fi

if [[ "$part" == package || "$part" == all ]]; then
    mkdir -p out
    bash scripts/package.sh A 0.1.0 "$((2 * GITHUB_RUN_NUMBER))"
    bash scripts/package.sh B 0.2.0 "$((2 * GITHUB_RUN_NUMBER + 1))"
    python3 scripts/verify-no-ui-fixtures.py out/*.ipa
fi
