#!/usr/bin/env bash
# On marked regression pushes, the full suite is a separate job. For the
# owner-requested tester handoff, only the two reported user journeys run.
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
native=()
case "${SPEAKLY_PARITY_SCOPE:-initial}" in
  initial) ;;
  tester-two)
    # Only the two previously timed-out user journeys; the real manual-card
    # edit/keep and delete/relaunch operations have independent case budgets.
    cases=(
      MediaFixtureTests/testSavedVideoMistakeReopensInReviewAndClearsWithoutLoadingYouTube
      ReviewRegressionTests/testManualFlashcardEditsCommitOnlyOnSaveAcrossRelaunch
      ReviewRegressionTests/testManualFlashcardDeletionRequiresConfirmationAndSurvivesRelaunch
    )
    ;;
  extended)
    cases+=(
      InterviewBankTests/testTypedCriteriaRequirePreviewBeforeGeneratedRoundAndAdaptiveFollowUp
      InterviewBankTests/testTypedCriteriaCanCancelDisclosureWithoutStartingInterview
      LearningCoverageUITests/testFilmDictationOpensSelectedCueAndReturnsToSameFilmLine
      MediaFixtureTests/testLibrarySameCaptionInTwoVideosRestoresOnlyTheChosenSourceWithoutAPlayer
      MediaFixtureTests/testSavedVideoMistakeReopensInReviewAndClearsWithoutLoadingYouTube
      MediaFixtureTests/testW31LocalImportValidThenBadReplacementKeepsLessonAndCanClose
      PublicCurriculumTests/testRefreshFailureKeepsLastGoodLessonsOpenable
      ReviewRegressionTests/testManualFlashcardEditsCommitOnlyOnSaveAcrossRelaunch
      ReviewRegressionTests/testManualFlashcardDeletionRequiresConfirmationAndSurvivesRelaunch
      StudioTopicListenFirstTests/testC19TopicListHidesAnswersUntilRevealedAndResetsOnSelection
      TodayTopicUITests/testLearningRoutesKeepBothCursorsWhenReturningToAnotherTab
      VisualParityUITests/testLibraryFilmMatchOpensSpecificNonfirstCue
    )
    native=(
      voiceFailuresAndCancellationNeverUnlockAnswers
      pronunciationRecordingIsOptInBoundedAndClearedOnChange
      mediaProgressCountsFirstValidManualOrTimedTakeOnly
      retellRecorderStartsOnlyAfterPermissionAndStopsBeforeReplay
      pickerAudioValidatesBeforeReplacingAndNeverEntersApprovedReview
      pickerDecodesStereoTailWithoutReadingBeyondEnd
      rejectedSavedMediaCandidateKeepsOriginalOpenAndPlayableByID
    )
    ;;
  *) echo "::error::Unknown Simulator regression scope"; exit 1 ;;
esac
options=()
if [[ "${SPEAKLY_PARITY_SCOPE:-initial}" == extended ]]; then
  options+=("-only-testing:SpeaklyPlaybackTests")
fi
for method in "${cases[@]}"; do options+=("-only-testing:SpeaklyUITests/$method"); done
log="$RUNNER_TEMP/speakly-parity-regressions.log"
xcodebuild -project Speakly.xcodeproj -scheme Speakly -configuration Debug \
  -destination "platform=iOS Simulator,arch=arm64,id=$device" -derivedDataPath "$RUNNER_TEMP/ui" \
  SPEAKLY_SHA="$GITHUB_SHA" -test-timeouts-enabled YES -default-test-execution-time-allowance 180 \
  -maximum-test-execution-time-allowance 240 -parallel-testing-enabled NO \
  -resultBundlePath "$RUNNER_TEMP/SpeaklyParityRegressions.xcresult" "${options[@]}" \
  test-without-building 2>&1 | python3 -u scripts/report-simulator.py --stream | tee "$log"
# A pass after a failure, an extra identity, or a duplicate does not satisfy the lane.
# bash 3 on macOS treats expansion of an empty array under nounset as an error.
expectations=("${cases[@]}")
if [[ "${SPEAKLY_PARITY_SCOPE:-initial}" == extended ]]; then expectations+=("${native[@]}"); fi
python3 - "$log" "${expectations[@]}" <<'PYREPORT'
from pathlib import Path
import os
import re
import sys
expected = sorted(name.replace("/", ".") for name in sys.argv[2:])
observed = []
started = []
for line in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    begin = re.fullmatch(r"(?:XCTest|Swift Testing) (\w+(?:[.]\w+)?): started", line)
    if begin:
        started.append(begin.group(1))
    match = re.fullmatch(r"XCTest (\w+\.\w+): (passed|failed) \([0-9.]+ seconds\)", line)
    if not match:
        match = re.fullmatch(r"Swift Testing (\w+): (passed|failed) after [0-9.]+ seconds", line)
    if match:
        observed.append(match.groups())
if os.environ.get("SPEAKLY_PARITY_SCOPE") == "tester-two" and sorted(started) != expected:
    sys.exit("An unrequested or duplicate tester case started, or an expected case did not start")
if sorted(observed) != [(name, "passed") for name in expected]:
    sys.exit("The marked Simulator scope did not pass each requested identity exactly once")
PYREPORT

if [[ "${SPEAKLY_PARITY_SCOPE:-initial}" == tester-two ]]; then
  # The stream proves identity and uniqueness. The independent xcresult total
  # also rejects hidden extra or skipped cases outside the allowlisted stream.
  xcrun xcresulttool get test-results summary --path "$RUNNER_TEMP/SpeaklyParityRegressions.xcresult" |
    python3 -c 'import json, sys
s = json.load(sys.stdin)
keys = ("passedTests", "failedTests", "skippedTests")
nums = [s.get(k) for k in keys]
total = s.get("totalTestCount", int(sys.argv[1]))
if any(type(n) is not int for n in nums) or nums != [int(sys.argv[1]), 0, 0] or type(total) is not int or total != int(sys.argv[1]) or s.get("expectedFailures", 0) or s.get("testFailures"):
    sys.exit("The exact tester journeys did not pass without extras, skips or failures")
print(f"Tester handoff: {nums[0]} named cases across two journeys, 0 failed, 0 skipped.")' "${#cases[@]}"
fi
