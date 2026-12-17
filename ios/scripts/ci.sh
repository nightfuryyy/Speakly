#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GITHUB_SHA:?Missing commit}" "${GITHUB_RUN_NUMBER:?Missing run number}" "${RUNNER_TEMP:?Missing runner workspace}"
xcrun swift-format lint -r App
xcodegen generate --spec project.yml
mkdir -p out
bash scripts/package.sh A 0.1.0 "$((2 * GITHUB_RUN_NUMBER))"
