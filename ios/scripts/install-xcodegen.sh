#!/usr/bin/env bash
# Verify the pinned Xcode, then install the pinned, checksummed XcodeGen release.
set -euo pipefail
: "${DEVELOPER_DIR:?Missing DEVELOPER_DIR}" "${RUNNER_TEMP:?Missing runner workspace}"
test -x "$DEVELOPER_DIR/usr/bin/xcodebuild" || { echo "::error::Pinned Xcode not installed: $DEVELOPER_DIR"; exit 1; }
xcodebuild -version
xcrun swift --version
xcrun swift-format --version
cd "$RUNNER_TEMP"
curl -fsSL --retry 3 https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip -o xcodegen.zip
echo '85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b  xcodegen.zip' | shasum -a 256 -c -
unzip -q -o xcodegen.zip
test -x "$RUNNER_TEMP/xcodegen/bin/xcodegen"
"$RUNNER_TEMP/xcodegen/bin/xcodegen" --version
if [[ -n "${GITHUB_PATH:-}" ]]; then echo "$RUNNER_TEMP/xcodegen/bin" >> "$GITHUB_PATH"; fi
