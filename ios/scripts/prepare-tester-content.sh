#!/usr/bin/env bash
# Generate the exact five resource folders declared in the app target, without
# running unrelated unit, UI, or web test suites during the requested handoff.
set -euo pipefail
cd "$(dirname "$0")/.."
node scripts/export-web-content.mjs
node scripts/export-review.mjs
node scripts/export-learning-library.mjs
node scripts/prepare-pronunciation.mjs --device-voice
node scripts/export-media.mjs
if [[ "$(uname)" == Darwin ]]; then node scripts/prepare-phonemes.mjs; bash scripts/prepare-voca.sh; fi
