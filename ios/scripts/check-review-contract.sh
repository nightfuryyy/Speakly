#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
proof="$(mktemp -d)"
trap 'rm -f "$proof/filtered.json" "$proof/profile.json" "$proof/cards.json" "$proof/native.json" "$proof/web-return.json" "$proof/returned-ok"; rmdir "$proof"' EXIT
export SPEAKLY_REVIEW_PROOF="$proof"
xcrun swift test --package-path Packages/SpeaklyKit --filter reviewWireRoundTrip
node scripts/review-wire.mjs
test -s "$proof/web-return.json"
xcrun swift test --package-path Packages/SpeaklyKit --filter reviewReturnedFromWeb
test -s "$proof/returned-ok"
