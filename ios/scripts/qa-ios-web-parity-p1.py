"""Isolated P1 Simulator checks. No artifacts, raw output or live service tests."""
import json
import os
import plistlib
import re
import signal
import subprocess as sp
import sys
import time
import shutil
from collections import Counter
from pathlib import Path
from uuid import UUID

APP_SHA = "d71920661d0f5f13cfb3c2a8def8d142cd419bf5"
APP_TREE = "81257106f6df951afc2cacb082d0c20af5e33ac8"
RUNTIME = "com.apple.CoreSimulator.SimRuntime.iOS-27-0"
MODEL = "com.apple.CoreSimulator.SimDeviceType.iPhone-17"
CLASS = "ProductionLaunchUITests"
METHOD = "testProductionAppColdLaunchAndRelaunchShowBundledToday"
SELECTOR = "SpeaklyUITests/" + CLASS + "/" + METHOD
# These commands don't need GitHub, provider or signing credentials.
ENV = {k: os.environ[k] for k in ("PATH", "HOME", "USER", "LOGNAME", "TMPDIR", "LANG",
                                 "LC_ALL", "DEVELOPER_DIR", "RUNNER_TEMP") if k in os.environ}


class PhaseError(Exception):
    pass


def require(condition, message):
    if not condition:
        raise PhaseError(message)


def replace_once(text, old, new):
    require(text.count(old) == 1, "Unexpected project template; no files were patched")
    return text.replace(old, new)



FOCUSED = (
    "SpeaklyUITests/RecordingRegressionTests/testFastLocalMatchEditsReplayAndOptInOnlyOnTheSamePrompt",
    "SpeaklyUITests/RecordingRegressionTests/testC13C16SameTakeFeedbackSurvivesCompareAndReplayButNotSentenceChange",
    "SpeaklyUITests/LearningLibraryTests/testQuickReplyRehydratesAnEditableTranscriptWithoutScoringTheQuestion",
    "SpeaklyUITests/StudyDocumentsTests/testDocumentAdapterTranscribesShadowButDoesNotGradeFreeResponse",
    "SpeaklyUITests/StudyTests/testLocalSpeechUnavailableKeepsTypingAndPlayback",
    "SpeaklyUITests/AdvancedNavigationTests/testRetellOffersFullFourMinuteRecordingButTimerNeverRequestsMicrophone",
    "SpeaklyUITests/InterviewBankTests/testTypedCriteriaRequirePreviewBeforeGeneratedRoundAndAdaptiveFollowUp",
    "SpeaklyUITests/PronunciationCoverageUITests/testSoundPairFailedListenKeepsQuizLockedThenNewPairResetsIt",
    "SpeaklyUITests/PronunciationCoverageUITests/testWordSearchUsesVietnameseCuesAndClearsTheTakeOnReset",
    "SpeaklyUITests/PronunciationCoverageUITests/testEverySoundModeRevealsTheExactTargetAndClearsItOnAdvance",
    "SpeaklyUITests/PronunciationCoverageUITests/testRepeatResultRestoresExactWordAndOnlyClearsChangedTake",
    "SpeaklyUITests/SupportAndWatchTests/testG07LocalReportShowsOnlySafeDetailsAndCanBeClearedWithoutSharing",
    "SpeaklyPlaybackTests",
)
PLAYBACK = (
    "voiceFailuresAndCancellationNeverUnlockAnswers",
    "pronunciationRecordingIsOptInBoundedAndClearedOnChange",
    "retellRecorderStartsOnlyAfterPermissionAndStopsBeforeReplay",
)


def focused_spec(original, cases):
    owners = sorted({case.split("/")[1] for case in cases if case.startswith("SpeaklyUITests/")})
    sources = "".join(f"      - path: UITests/{owner}.swift\n" for owner in ["FixtureUI"] + owners)
    text = replace_once(original, "      - path: UITests\n", sources)
    if cases == (SELECTOR,):
        text = replace_once(text, "        - SpeaklyPlaybackTests\n        - SpeaklyUITests\n",
                            "        - SpeaklyUITests\n")
        text = replace_once(text, "    test:\n      config: Debug\n", "    test:\n      config: Release\n")
    require(text.split("\n  SpeaklyPlaybackTests:")[0] == original.split("\n  SpeaklyPlaybackTests:")[0],
            "Application target did not remain byte-identical")
    return text


def exact_cases(ios, release):
    cases = (SELECTOR,) if release else FOCUSED
    for case in cases:
        if case == "SpeaklyPlaybackTests":
            sources = list((ios / "NativeTests").glob("*.swift"))
            require([x.name for x in sources] == ["PronunciationPlaybackTests.swift"],
                    "Unexpected playback test source")
            names = re.findall(r"@Test\s+func\s+(\w+)\(", sources[0].read_text(encoding="utf-8"))
            require(Counter(names) == Counter(PLAYBACK), "Unexpected playback methods")
        else:
            target, cls, method = case.split("/")
            s = (ios / "UITests" / (cls + ".swift")).read_text(encoding="utf-8")
            require(target == "SpeaklyUITests" and len(re.findall(r"\bfunc " + method + r"\(", s)) == 1,
                    "Cannot find exact XCTest selector")
    return cases


def bounded(label, argv, timeout, cwd, log, *, inspect_failure=False):
    print("::notice::" + label + " started", flush=True)
    start = time.monotonic()
    with log.open("wb") as sink:
        with sp.Popen(argv, cwd=cwd, env=ENV, start_new_session=True,
                      stdout=sink, stderr=sp.STDOUT, stdin=sp.DEVNULL) as proc:
            try:
                status = proc.wait(timeout=timeout)
            except sp.TimeoutExpired:
                try:
                    os.killpg(proc.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
                try:
                    proc.wait(timeout=8)
                except sp.TimeoutExpired:
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    proc.wait(timeout=8)
                raise PhaseError(f"{label} timed out ({timeout}s); no result for that phase") from None
    elapsed = round(time.monotonic() - start)
    if status:
        if not inspect_failure:
            # Log only fixed file/line tokens from project source, never
            # compiler argument dumps, test detail strings or absolute paths.
            if label == "Generic arm64 Simulator compile":
                raw = log.read_text(encoding="utf-8", errors="replace")
                if "Unable to find a destination matching" in raw or "Ineligible destinations" in raw:
                    print("::error::Pinned generic Simulator destination was not accepted")
                pattern = r"/(?:App|UITests|Sources/[\w-]+)/([\w-]+\.swift):(\d+)(?::\d+)?: error:"
                for file, line in sorted(set(re.findall(pattern, raw, flags=re.ASCII)))[:12]:
                    print(f"::error::Swift build diagnostic: {file}:{line}")
            raise PhaseError(f"{label} failed after {elapsed}s (exit {status})")
        print(f"::notice::{label} exited {status} after {elapsed}s", flush=True)
    else:
        print(f"::notice::{label} completed after {elapsed}s", flush=True)
    return status


def read_metadata(path):
    require(path.stat().st_size < 2_000_000, "Unexpectedly large runner metadata")
    return json.loads(path.read_bytes())


def exact_source(root):
    require(os.environ.get("GITHUB_ACTIONS") == "true", "This lane requires a disposable hosted runner")
    require(sp.check_output(["git", "rev-parse", "HEAD"], cwd=root, env=ENV, text=True).strip() == APP_SHA
            and sp.check_output(["git", "rev-parse", "HEAD^{tree}"], cwd=root, env=ENV, text=True).strip() == APP_TREE,
            "Wrong application source")
    return root / "ios"


def work_directory():
    base = Path(ENV["RUNNER_TEMP"]).resolve(strict=True)
    path = base / "speakly-ios-p1-qa"
    require(not path.is_symlink(), "Invalid local QA state directory")
    return path


def read_uuid(text):
    value = str(UUID(text)).upper()
    require(value == text.upper(), "Noncanonical simulator id")
    return value


def expected_labels(cases):
    labels = {"XCTest " + cls + "." + method
              for _, cls, method in (x.split("/") for x in cases if x != "SpeaklyPlaybackTests")}
    if "SpeaklyPlaybackTests" in cases:
        labels.update("Swift Testing " + name for name in PLAYBACK)
    return labels


def verdict(cases, events, summary, status):
    labels = expected_labels(cases)
    seen = Counter()
    for line in events:
        name, _, outcome = line.partition(": ")
        if name.startswith(("XCTest ", "Swift Testing ")):
            seen[name, outcome.partition(" ")[0]] += 1
            if name in labels:
                print(line, flush=True)
    require(status == 0, "Selected XCTest did not pass")
    require(seen == Counter({(name, event): 1 for name in labels for event in ("started", "passed")}),
            "Missing, duplicate or unexpected selected test identity")
    require(summary.get("passedTests") == len(labels) and summary.get("failedTests") == 0
            and summary.get("skippedTests") == 0 and summary.get("expectedFailures") == 0,
            "Independent test counts disagree with exact test events")
    return len(labels)


def preparation(root, release, xcodegen):
    ios = exact_source(root)
    work = work_directory()
    work.mkdir(mode=0o700)
    path = ios / ".qa-reviewed-p1.yml"
    require(not path.exists() and not path.is_symlink(), "Unexpected disposable project path")
    path.write_text(focused_spec((ios / "project.yml").read_text(encoding="utf-8"), exact_cases(ios, release)),
                    encoding="utf-8")
    try:
        bounded("Generate scoped Xcode project", [str(xcodegen), "generate", "--spec", str(path)],
                45, ios, work / "project.log")
    finally:
        path.unlink(missing_ok=True)


def product(ios, work, release):
    products = work / "derived/Build/Products"
    folder = ("Release" if release else "Debug") + "-iphonesimulator"
    app = products / folder / "Speakly.app"
    plist = plistlib.loads((app / "Info.plist").read_bytes())
    require(plist.get("SpeaklyCommit") == APP_SHA
            and plist.get("CFBundleIdentifier") == "com.nightfuryyy.speakly"
            and plist.get("CFBundleSupportedPlatforms") == ["iPhoneSimulator"],
            "Built Simulator product does not match audited candidate")
    executable = app / "Speakly"
    arch = sp.check_output(["xcrun", "lipo", "-archs", str(executable)], cwd=ios, env=ENV, timeout=25)
    require(arch.strip() == b"arm64", "Unexpected Simulator architecture")
    if release:
        binary = executable.read_bytes()
        require(b"-uiTesting" not in binary and b"-preflightSmoke" not in binary,
                "Release product has fixture markers")
    files = sorted(products.glob("*.xctestrun"))
    require(len(files) == 1 and files[0].is_file(), "Expected one generic Simulator xctestrun")
    return files[0]


def build(root, release):
    ios, work = exact_source(root), work_directory()
    command = ["xcodebuild", "-project", "Speakly.xcodeproj", "-scheme", "Speakly",
               "-configuration", "Release" if release else "Debug",
               "-destination", "generic/platform=iOS Simulator", "-arch", "arm64",
               "-derivedDataPath", str(work / "derived"), "SPEAKLY_SHA=" + APP_SHA]
    if release:
        command.append("SWIFT_ACTIVE_COMPILATION_CONDITIONS=INSTALL_B")
    bounded("Generic arm64 Simulator compile", command + ["-quiet", "build-for-testing"],
            930, ios, work / "build.log")
    product(ios, work, release)
    (work / "build.ready").touch(exist_ok=False)
    print("::notice::Verified exact iPhoneSimulator product and xctestrun before boot.", flush=True)


def boot(root):
    ios, work = exact_source(root), work_directory()
    require((work / "build.ready").is_file(), "No verified generic build; refusing to boot")
    bounded("List available iOS Simulator runtimes", ["xcrun", "simctl", "list", "runtimes", "-j"],
            25, ios, work / "runtimes.json")
    require(any(r.get("identifier") == RUNTIME and r.get("isAvailable") is True
                for r in read_metadata(work / "runtimes.json")["runtimes"]),
            "Exact iOS 27.0 runtime unavailable")
    bounded("Create disposable iPhone 17", ["xcrun", "simctl", "create", "Speakly P1 QA", MODEL, RUNTIME],
            30, ios, work / "new.txt")
    uuid = read_uuid((work / "new.txt").read_text(encoding="utf-8").strip())
    (work / "device.id").write_text(uuid, encoding="ascii")
    bounded("Boot fresh iPhone 17 Simulator/iOS 27.0", ["xcrun", "simctl", "bootstatus", uuid, "-b"],
            230, ios, work / "boot.log")
    (work / "boot.ready").touch(exist_ok=False)


def test(root, release):
    ios, work = exact_source(root), work_directory()
    require((work / "boot.ready").is_file(), "No verified boot")
    xctestrun = product(ios, work, release)
    uuid = read_uuid((work / "device.id").read_text(encoding="ascii"))
    cases = exact_cases(ios, release)
    xcresult, log = work / "selected.xcresult", work / "selected.log"
    cmd = ["xcodebuild", "-xctestrun", str(xctestrun), "-destination", "platform=iOS Simulator,id=" + uuid,
           "-parallel-testing-enabled", "NO", "-test-timeouts-enabled", "YES",
           "-default-test-execution-time-allowance", "180", "-maximum-test-execution-time-allowance", "240",
           "-resultBundlePath", str(xcresult)] + ["-only-testing:" + case for case in cases]
    status = bounded("Run exactly the selected cases", cmd + ["test-without-building"], 420 if release else 1050,
                     ios, log, inspect_failure=True)
    with log.open("rb") as raw:
        lines = sp.run([sys.executable, str(ios / "scripts/report-simulator.py"), "--stream"], cwd=ios, env=ENV,
                       stdin=raw, capture_output=True, text=True, timeout=35, check=True).stdout.splitlines()
    for line in lines:
        if re.fullmatch(r"::error::XCTest [\w-]+\.swift:\d+: [\w ()-]+", line):
            print(line, flush=True)
    require(xcresult.is_dir(), "Selected test produced no result bundle")
    metadata = work / "counts.json"
    bounded("Read exact result counts", ["xcrun", "xcresulttool", "get", "test-results", "summary", "--path",
                                         str(xcresult)], 35, ios, metadata)
    count = verdict(cases, lines, read_metadata(metadata), status)
    print(f"Verified exact {count} selected case(s) with no failures or skips.")
    if release:
        print("Verified two ordinary fixture-free Release launches. Simulator evidence only.")


def cleanup(root):
    work = work_directory()
    record = work / "device.id"
    if record.is_file() and not record.is_symlink():
        uuid = read_uuid(record.read_text(encoding="ascii"))
        for operation in ("shutdown", "delete"):
            try:
                p = sp.run(["xcrun", "simctl", operation, uuid], cwd=root, env=ENV, timeout=25,
                           stdout=sp.DEVNULL, stderr=sp.DEVNULL)
                if p.returncode and operation == "delete":
                    print("::warning::Disposable device deletion not confirmed")
            except sp.TimeoutExpired:
                print("::warning::Disposable Simulator cleanup reached time limit")
    if work.is_dir():
        shutil.rmtree(work)


if __name__ == "__main__":
    try:
        phase, lane, checkout, *rest = sys.argv[1:]
        require(lane in ("focused-debug", "release-startup"), "Invalid QA lane")
        release = lane == "release-startup"
        root = Path(checkout).resolve(strict=True)
        if phase == "prepare" and len(rest) == 1:
            preparation(root, release, Path(rest[0]).resolve(strict=True))
        elif phase == "build" and not rest:
            build(root, release)
        elif phase == "boot" and not rest:
            boot(root)
        elif phase == "test" and not rest:
            test(root, release)
        elif phase == "cleanup" and not rest:
            cleanup(root)
        else:
            raise PhaseError("Unknown QA phase")
    except PhaseError as error:
        print("::error::" + str(error), flush=True)
        sys.exit(1)
    except (OSError, ValueError, KeyError, sp.SubprocessError):
        print("::error::Invalid local tooling, product or result metadata; no passing verdict", flush=True)
        sys.exit(1)
