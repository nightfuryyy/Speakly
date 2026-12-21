#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
label=$1
version=$2
number=$3
output="$RUNNER_TEMP/speakly-$label"
log="$RUNNER_TEMP/package-$label.log"
if ! xcodebuild -project Speakly.xcodeproj -scheme Speakly -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath "$output" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEBUG_INFORMATION_FORMAT=dwarf-with-dsym \
    CURRENT_PROJECT_VERSION="$number" MARKETING_VERSION="$version" SPEAKLY_SHA="$GITHUB_SHA" \
    SWIFT_ACTIVE_COMPILATION_CONDITIONS="INSTALL_$label" build -quiet > "$log" 2>&1; then
    cat "$log"
    python3 scripts/annotate-swift.py "$log" "${GITHUB_WORKSPACE:-$PWD/..}" || true
    grep -m 5 -E "error:|failed" "$log" | sed 's/^/::error::Release build: /' | cut -c1-400 || true
    exit 1
fi
cat "$log"
app="$output/Build/Products/Release-iphoneos/Speakly.app"
test -x "$app/Speakly"
mkdir -p "$output/Payload"
ditto --norsrc "$app" "$output/Payload/Speakly.app"
ipa="$PWD/out/Speakly-$label-$version-$number.ipa"
(cd "$output" && ditto -c -k --norsrc --keepParent Payload "$ipa")
python3 scripts/verify-ipa.py "$ipa" "$version" "$number" "$GITHUB_SHA"
shasum -a 256 "$ipa"
