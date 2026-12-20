#!/usr/bin/env python3
"""Fail Release packaging if simulator fixture entry points survive linking."""
from argparse import ArgumentParser
from pathlib import Path, PurePosixPath
from zipfile import ZipFile


MARKERS = (
    b"SimulatorStudioAI",
    b"SimulatorStudioMedia",
    b"StudioAudioFixtureData",
    b"-mockStudioAudio",
    b"Fixture station dictation",
    b"SimulatorReviewFiles",
    b"SimulatorReviewReminder",
    b"-reminderFixture",
    b"review.fixture.pending",
    b"review.fixture.tap",
    b"speakly-ui-test-fixture-model",
    b"speakly-ui-review-fixture-",
    b"review.fixture.import.",
    b"review.fixture.export.",
    b"-mockStudio",
    b"-mockKeyRemoval",
    b"-mockRecording",
    b"SimulatorRecordingAudio",
    b"Synthetic transcript for take",
    b"-reviewFilesFixture",
    b"-reviewFixtureLargeText",
    b"-reviewFixtureRecoveredBookmarks",
    b"-reviewFixtureUnreadableSnapshot",
    b"-fixtureRun",
    b"-preflightSmoke",
    b"speakly-ready-",
    b"SimulatorPronunciationAudio",
    b"-exerciseSpeech",
    b"-exerciseRoutineAudio",
    b"-exerciseVoiceControls",
    b"-mockTesterEnrollment",
    b"-mockTranscriptCoach",
    b"Verified text-only coaching receipt.",
    b"SimulatorEnrollmentWire",
    b"SimulatorRecordingFallback",
    b"-exerciseAudioRecovery",
    b"Verified fallback receipt",
    b"SimulatorLessonFixtures",
    b"-curriculumLessonFixture",
    b"-studyDocumentFixture",
    b"studySimulatedPickerURL",
    b"-watchOpenBlocked",
    b"SimulatorSmoke",
    b"SimulatorMediaFiles",
    b"SimulatorMediaPicker",
    b"SimulatorMediaChoice",
    b"-mediaFilesFixture",
    b"-mediaCompareSourceFixture",
    b"-mediaDueSourceFixture",
    b"speakly-ui-media-fixture-",
    b"media.local.fixture.choose.",
    b"youtube.captions.fixture.choose.",
    b"youtube.captions.fixture.seedFailed",
)


def verify(ipa: Path) -> None:
    with ZipFile(ipa) as archive:
        candidates = [
            row for row in archive.infolist()
            if (parts := PurePosixPath(row.filename).parts) and len(parts) == 3
            and parts[0] == "Payload" and parts[1].endswith(".app") and parts[2] == "Speakly"
        ]
        if len(candidates) != 1 or candidates[0].file_size <= 0:
            raise SystemExit(f"{ipa.name}: expected one Release Speakly executable")
        span = max(map(len, MARKERS)) - 1
        with archive.open(candidates[0]) as binary:
            previous = b""
            while block := binary.read(1024 * 1024):
                window = previous + block
                if any(token in window for token in MARKERS):
                    raise SystemExit(f"{ipa.name}: simulator fixture marker in Release executable")
                previous = window[-span:]
    print(f"{ipa.name}: no simulator fixture markers in the executable")


if __name__ == "__main__":
    cli = ArgumentParser()
    cli.add_argument("ipa", nargs="+", type=Path)
    for artifact in cli.parse_args().ipa:
        verify(artifact)
