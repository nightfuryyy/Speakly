#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GITHUB_SHA:?Missing commit}" "${GITHUB_RUN_NUMBER:?Missing run number}" "${RUNNER_TEMP:?Missing runner workspace}"
part="${1:-all}"

# Job logs need a GitHub sign-in; annotations do not. Surface the first compiler errors.
annotate_compile() {
    python3 - "$1" "${GITHUB_WORKSPACE:-$PWD/..}" <<'PYTHON' || true
import re, sys

root = sys.argv[2].rstrip("/") + "/"
seen = set()
for line in open(sys.argv[1], errors="replace"):
    m = re.match(r"^(/[^:]+):(\d+):(\d+): error: (.*)$", line.rstrip())
    if not m or m.groups() in seen:
        continue
    seen.add(m.groups())
    path = m[1][len(root):] if m[1].startswith(root) else m[1]
    message = m[4].replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
    print(f"::error file={path},line={m[2]},col={m[3]}::{message}")
    if len(seen) >= 10:
        break
PYTHON
}
case "$part" in
    all|prepare|compile|smoke|simulator|focused|package|release) ;;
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
    # Raw test output is ephemeral on this runner, never an uploaded artifact.
    # Keep only this run, not the separate round-trip checks below.
    xcrun swift test --package-path Packages/SpeaklyKit 2>&1 | tee "$RUNNER_TEMP/speakly-core.log"
    bash scripts/check-review-contract.sh
    xcodegen generate --spec project.yml
fi

if [[ "$part" == compile || "$part" == smoke || "$part" == simulator || "$part" == focused || "$part" == all ]]; then
    device="$(xcrun simctl list devices available -j | python3 scripts/select-simulator.py "$SPEAKLY_SIM_RUNTIME")"
    common=(-project Speakly.xcodeproj -scheme Speakly -configuration Debug
            -destination "platform=iOS Simulator,arch=arm64,id=$device"
            -derivedDataPath "$RUNNER_TEMP/ui" SPEAKLY_SHA="$GITHUB_SHA")
fi

if [[ "$part" == compile || "$part" == all ]]; then
    # Overlap a cold simulator boot with the existing ~1 min compile.
    # bootstatus -b is also safe for an already booted device.
    began=$SECONDS
    python3 - "$device" <<'PYTHON' &
import subprocess, sys, time

start = time.monotonic()
try:
    subprocess.run(["xcrun", "simctl", "bootstatus", sys.argv[1], "-b"], check=True, timeout=360,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
except subprocess.TimeoutExpired:
    sys.exit("::error::Simulator boot timed out after 360s")
except (OSError, subprocess.CalledProcessError):
    sys.exit("::error::Simulator failed to boot on the pinned iOS runtime")
print(f"Simulator boot alone: {time.monotonic() - start:.1f}s")
PYTHON
    boot=$!
    build=0
    compile_log="$RUNNER_TEMP/compile.log"
    xcodebuild "${common[@]}" build-for-testing -quiet > "$compile_log" 2>&1 || build=$?
    cat "$compile_log"
    if (( build != 0 )); then annotate_compile "$compile_log"; fi
    echo "App and test compilation alone: $(( SECONDS - began ))s"
    if ! wait "$boot"; then exit 1; fi
    if (( build != 0 )); then exit "$build"; fi
    echo "Compile and boot: $(( SECONDS - began ))s"
fi

# The configuration testers install: Release, device SDK, unsigned, same flags as package.sh.
if [[ "$part" == release ]]; then
    xcodegen generate --spec project.yml
    release_log="$RUNNER_TEMP/release.log"
    build=0
    xcodebuild -project Speakly.xcodeproj -scheme Speakly -configuration Release \
        -destination 'generic/platform=iOS' -derivedDataPath "$RUNNER_TEMP/release" \
        CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO SPEAKLY_SHA="$GITHUB_SHA" \
        SWIFT_ACTIVE_COMPILATION_CONDITIONS="INSTALL_B" build -quiet > "$release_log" 2>&1 || build=$?
    cat "$release_log"
    if (( build != 0 )); then annotate_compile "$release_log"; exit "$build"; fi
fi

if [[ "$part" == smoke || "$part" == all ]]; then
    python3 scripts/smoke-simulator.py "$device" "$RUNNER_TEMP/ui/Build/Products/Debug-iphonesimulator/Speakly.app"
fi

if [[ "$part" == simulator || "$part" == focused || "$part" == all ]]; then
    stream=--stream
    summary=--summary
    if [[ "$part" == focused ]]; then
        # Read trusted selector arguments as individual array elements. Do
        # not evaluate shell fragments, and never silently run an empty list.
        options="$RUNNER_TEMP/speakly-focus"
        python3 scripts/report-simulator.py --focus-selectors > "$options"
        test -s "$options"
        while IFS= read -r selector; do common+=("$selector"); done < "$options"
        stream=--focus-stream
        summary=--focus-summary
    fi
    status=0
    began=$SECONDS
    if xcodebuild "${common[@]}" \
        -resultBundlePath "$RUNNER_TEMP/Speakly.xcresult" \
        -test-timeouts-enabled YES -default-test-execution-time-allowance 180 \
        -maximum-test-execution-time-allowance 240 -parallel-testing-enabled NO \
        test-without-building 2>&1 | python3 -u scripts/report-simulator.py "$stream" |
        tee "$RUNNER_TEMP/speakly-simulator.log"; then
        status=0
    else
        failures=("${PIPESTATUS[@]}")
        # A diagnostic identity mismatch must not mask Xcode's own exit code.
        status="${failures[0]}"
        if (( status == 0 )); then status=1; fi
    fi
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
        python3 scripts/report-simulator.py "$summary" || verify=$?
    if (( status != 0 )); then exit "$status"; fi
    if (( verify != 0 )); then exit "$verify"; fi
fi

if [[ "$part" == package || "$part" == all ]]; then
    mkdir -p out
    bash scripts/package.sh A 0.1.0 "$((2 * GITHUB_RUN_NUMBER))"
    bash scripts/package.sh B 0.2.0 "$((2 * GITHUB_RUN_NUMBER + 1))"
    python3 scripts/verify-no-ui-fixtures.py out/*.ipa
fi
