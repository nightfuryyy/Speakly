#!/usr/bin/env bash
# Optional fast feedback on the learning-parity branch only. The normal full
# suite, logs and strict completeness gate run separately on the same commit.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${RUNNER_TEMP:?Missing job workspace}" "${SPEAKLY_SIM_RUNTIME:?Missing iOS runtime}" "${GITHUB_SHA:?Missing exact build}"
device="$(xcrun simctl list devices available -j | python3 scripts/select-simulator.py "$SPEAKLY_SIM_RUNTIME")"
cases=(
  DictationHistoryUITests/testBundledDictationRestoresScoreButNeverRestoresDraft
  DictationHistoryUITests/testMissedWordCardStartsFromReferenceAndRequiresMeaning
  InterviewBankTests/testQuickInterviewBackReturnsToLibraryWithoutOpeningSetup
  LearningCoverageUITests/testContextualFilmErrorClearsTheReviewDueCountWhenRetriedExactly
)
options=()
for method in "${cases[@]}"; do options+=("-only-testing:SpeaklyUITests/$method"); done
log="$RUNNER_TEMP/speakly-parity-regressions.log"
xcodebuild -project Speakly.xcodeproj -scheme Speakly -configuration Debug \
  -destination "platform=iOS Simulator,arch=arm64,id=$device" -derivedDataPath "$RUNNER_TEMP/ui" \
  SPEAKLY_SHA="$GITHUB_SHA" -test-timeouts-enabled YES -default-test-execution-time-allowance 180 \
  -maximum-test-execution-time-allowance 240 -parallel-testing-enabled NO \
  -resultBundlePath "$RUNNER_TEMP/SpeaklyParityRegressions.xcresult" "${options[@]}" \
  test-without-building 2>&1 | python3 -u scripts/report-simulator.py --stream | tee "$log"
# A pass after a failure, an extra identity, or a duplicate does not satisfy the lane.
python3 - "$log" "${cases[@]}" <<'PYREPORT'
from pathlib import Path
import re
import sys
expected = sorted(name.replace("/", ".") for name in sys.argv[2:])
observed = []
for line in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    match = re.fullmatch(r"XCTest (\w+\.\w+): (passed|failed) \([0-9.]+ seconds\)", line)
    if match:
        observed.append(match.groups())
if sorted(observed) != [(name, "passed") for name in expected]:
    sys.exit("The marked Simulator scope did not pass each requested identity exactly once")
PYREPORT
