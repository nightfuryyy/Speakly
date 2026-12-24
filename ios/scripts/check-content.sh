#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
node scripts/export-web-content.mjs
node scripts/check-subset.mjs
node scripts/export-review.mjs
node scripts/review-wire.mjs
node scripts/export-learning-library.mjs
node scripts/prepare-pronunciation.mjs --device-voice
node --test scripts/test-pronunciation.mjs
node scripts/test-learning-library.mjs
node scripts/export-media.mjs
if [[ "$(uname)" == Darwin ]]; then
    node scripts/prepare-phonemes.mjs
    bash scripts/prepare-voca.sh
    if [[ "$(uname -m)" == arm64 ]]; then
        binary=$(mktemp "${TMPDIR:-/tmp}/test-voca.XXXXXXXX")
        trap 'rm -f "$binary"' EXIT
        xcrun swiftc -O -swift-version 6 -target arm64-apple-macosx14.0 Packages/SpeaklyKit/Sources/SpeaklyServices/MicroVoca/*.swift \
            scripts/test-voca.swift -o "$binary"
        "$binary" "$PWD/Generated/MicroVoca"
    fi
else
    python3 scripts/voca-catalog.py
fi
node scripts/check-advanced.mjs
node scripts/check-studio-fixtures.mjs
node scripts/check-ai-contract.mjs
node scripts/check-interview-bank.mjs
node --test scripts/test-youtube-captions.mjs
node scripts/check-study-documents.mjs
node scripts/check-public-curriculum.mjs
bash scripts/arch-guard.sh
python3 scripts/test-build-contract.py
