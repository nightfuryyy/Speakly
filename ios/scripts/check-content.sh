#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
node scripts/export-web-content.mjs
node scripts/check-subset.mjs
bash scripts/arch-guard.sh
python3 scripts/test-build-contract.py
