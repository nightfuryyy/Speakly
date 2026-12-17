#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GITHUB_SHA:?Missing commit}" "${GITHUB_RUN_NUMBER:?Missing run number}" "${RUNNER_TEMP:?Missing runner workspace}"
node scripts/export-web-content.mjs
node scripts/check-subset.mjs
bash scripts/arch-guard.sh
xcrun swift-format lint -r App Packages/SpeaklyKit/Sources Packages/SpeaklyKit/Tests UITests
xcrun swift test --package-path Packages/SpeaklyKit
xcodegen generate --spec project.yml
xcrun simctl list devices available
device="$(xcrun simctl list devices available -j | python3 scripts/select-simulator.py)"
xcodebuild -project Speakly.xcodeproj -scheme Speakly -configuration Debug \
    -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$RUNNER_TEMP/ui" \
    -resultBundlePath "$RUNNER_TEMP/Speakly.xcresult" \
    -parallel-testing-enabled NO SPEAKLY_SHA="$GITHUB_SHA" test -quiet
mkdir -p out
bash scripts/package.sh A 0.1.0 "$((2 * GITHUB_RUN_NUMBER))"
bash scripts/package.sh B 0.2.0 "$((2 * GITHUB_RUN_NUMBER + 1))"
