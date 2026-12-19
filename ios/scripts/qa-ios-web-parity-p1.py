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


 
def diagnostic_lines(raw):
    # Known tool errors only. Do not echo build commands, request payloads,
    # arbitrary error bodies, simulator IDs, usernames or full paths.
    clean = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", raw)
    known = (
        "Unable to find a destination matching the provided destination specifier",
        "Ineligible destinations for the",
        "A build only device cannot be used to run this target",
        "A build-only device cannot be used to run this target",
        "The destination you have selected does not support the Test action",
        "The scheme Speakly is not currently configured for the test action",
        "Scheme Speakly is not currently configured for the test action",
        "The project named \"Speakly\" does not contain a scheme named \"Speakly\"",
        "The project does not contain a scheme named \"Speakly\"",
        "There are no test bundles available to test",
        "iOS 27.0 is not installed",
        "Tests must be run on a concrete device",
        "The iOS Simulator platform is not available",
        "Supported platforms for the buildables in the current scheme is empty",
        "No space left on device",
        "Scheme 'Speakly' is not currently configured for the test action",
        "The Xcode project does not contain a scheme named Speakly",
        "The scheme has no test action",
        "The selected device is not available",
        "No devices are available for testing",
        "SDK \"iphonesimulator\" cannot be located",
        "Failed to build the workspace dependency graph",
        "Could not resolve package dependencies",
    )
    lines = []
    for phrase in known:
        if phrase.lower() in clean.lower():
            lines.append("Xcode diagnostic: " + phrase)
    pattern = r"(?:^|/)(?:App|UITests|NativeTests|Sources/[\w-]+)/([\w-]+\.(?:swift|c|h)):(\d+)(?::\d+)?: error:"
    for file, line in sorted(set(re.findall(pattern, clean, flags=re.ASCII | re.MULTILINE)))[:16]:
        lines.append(f"Compiler source: {file}:{line}")
    return lines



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
        # Preserve the same sanitized fatal information on status 70, 65 or
        # any other nonzero status. Retain raw local bytes only until cleanup.
        raw = log.read_text(encoding="utf-8", errors="replace")
        diagnostics = diagnostic_lines(raw)
        for detail in diagnostics:
            print("::notice::" + detail, flush=True)
        if not diagnostics:
            print("::notice::No allowlisted destination, scheme, SDK or source-file error found", flush=True)
        if not inspect_failure:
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
    require(b"arm64" in arch.split(), "Missing native arm64 Simulator slice")
    if release:
        binary = executable.read_bytes()
        require(b"-uiTesting" not in binary and b"-preflightSmoke" not in binary,
                "Release product has fixture markers")
    files = sorted(products.glob("*.xctestrun"))
    require(len(files) == 1 and files[0].is_file(), "Expected one concrete Simulator xctestrun")
    return files[0]



def last_json(path, shape):
    require(path.stat().st_size < 8_000_000, "Unusually large Xcode metadata")
    data = path.read_text(encoding="utf-8", errors="strict")
    prefix = "{" if shape is dict else "["
    for match in reversed(list(re.finditer(r"(?m)^[ \t]*" + re.escape(prefix), data))):
        try:
            obj, _ = json.JSONDecoder().raw_decode(data, data.find(prefix, match.start()))
        except ValueError:
            continue
        if isinstance(obj, shape):
            return obj
    raise PhaseError("Xcode did not provide the expected structured metadata")


def config(release):
    return "Release" if release else "Debug"


def settings_ok(rows):
    for row in rows:
        if isinstance(row, dict) and row.get("target") == "Speakly":
            settings = row.get("buildSettings", {})
            if isinstance(settings, dict):
                return (settings.get("PLATFORM_NAME") == "iphonesimulator"
                        and "arm64" in settings.get("ARCHS", "").split())
    return False


def stopped_device(ios, work, uuid, filename):
    path = work / filename
    bounded("Verify only our Simulator is stopped", ["xcrun", "simctl", "list", "devices", "-j"],
            25, ios, path)
    devices = read_metadata(path)["devices"].get(RUNTIME, [])
    require(sum(d.get("udid") == uuid and d.get("state") == "Shutdown" and d.get("isAvailable") is True
                for d in devices) == 1,
            "Cannot prove this exact fresh iOS 27.0 device is stopped")


def preflight(root, release):
    ios, work = exact_source(root), work_directory()
    headers = ["xcodebuild", "-project", "Speakly.xcodeproj"]
    plist = work / "scheme.json"
    bounded("List selected XcodeGen schemes", headers + ["-list", "-json"], 50, ios, plist)
    listing = last_json(plist, dict)
    require("Speakly" in listing.get("project", {}).get("schemes", []),
            "Generated project is missing the Speakly test scheme")
    scoped = headers + ["-scheme", "Speakly", "-configuration", config(release)]
    destinations = work / "destinations.txt"
    bounded("List eligible Speakly destinations", scoped + ["-showdestinations"], 50, ios, destinations)
    shown = destinations.read_text(encoding="utf-8", errors="replace")
    eligible = shown.partition("Ineligible destinations")[0]
    generic = "Any iOS Simulator Device" in eligible or "DVTiOSDeviceSimulatorPlaceholder" in eligible
    print("::notice::Eligible generic Simulator placeholder advertised: " + ("yes" if generic else "no"))
    generic_settings = work / "generic.json"
    generic_rc = bounded("Probe generic iPhoneSimulator build settings without -arch",
                         scoped + ["-destination", "generic/platform=iOS Simulator", "-showBuildSettings", "-json"],
                         60, ios, generic_settings, inspect_failure=True)
    valid_generic = False
    if generic_rc == 0:
        try:
            valid_generic = settings_ok(last_json(generic_settings, list))
        except PhaseError:
            pass
    print("::notice::Generic iPhoneSimulator/arm64 build-settings evidence: " + ("yes" if valid_generic else "no"))
    # Generic settings do not prove a runnable XCTest-host destination. The
    # previous generic build returned exit 70. A fresh stopped concrete device
    # keeps compilation separate from Simulator boot and avoids a blind repeat.
    bounded("List available iOS Simulator runtimes", ["xcrun", "simctl", "list", "runtimes", "-j"],
            25, ios, work / "runtimes.json")
    require(any(r.get("identifier") == RUNTIME and r.get("isAvailable") is True
                for r in read_metadata(work / "runtimes.json")["runtimes"]),
            "Exact iOS 27.0 runtime unavailable")
    bounded("Create but do not boot a fresh iPhone 17", ["xcrun", "simctl", "create", "Speakly P1 QA", MODEL, RUNTIME],
            30, ios, work / "new.txt")
    uuid = read_uuid((work / "new.txt").read_text(encoding="utf-8").strip())
    (work / "device.id").write_text(uuid, encoding="ascii")
    concrete = work / "concrete.json"
    bounded("Verify the stopped iOS 27 destination's build settings",
            scoped + ["-destination", "platform=iOS Simulator,id=" + uuid, "-showBuildSettings", "-json"],
            60, ios, concrete)
    require(settings_ok(last_json(concrete, list)), "Stopped destination did not resolve iPhoneSimulator/arm64 app settings")
    stopped_device(ios, work, uuid, "preflight-device.json")
    (work / "preflight.ready").touch(exist_ok=False)
    print("::notice::Pinned Speakly scheme and stopped native iOS 27 Simulator destination verified.", flush=True)


def build(root, release):
    ios, work = exact_source(root), work_directory()
    require((work / "preflight.ready").is_file(), "No verified settings or stopped destination")
    uuid = read_uuid((work / "device.id").read_text(encoding="ascii"))
    stopped_device(ios, work, uuid, "prebuild-device.json")
    command = ["xcodebuild", "-project", "Speakly.xcodeproj", "-scheme", "Speakly",
               "-configuration", config(release), "-destination", "platform=iOS Simulator,id=" + uuid,
               "-derivedDataPath", str(work / "derived"), "SPEAKLY_SHA=" + APP_SHA]
    if release:
        command.append("SWIFT_ACTIVE_COMPILATION_CONDITIONS=INSTALL_B")
    bounded("Compile arm64 Simulator app and selected test targets", command + ["-quiet", "build-for-testing"],
            930, ios, work / "build.log")
    product(ios, work, release)
    stopped_device(ios, work, uuid, "postbuild-device.json")
    (work / "build.ready").touch(exist_ok=False)
    print("::notice::Exact approved app and test product verified while Simulator remained stopped.", flush=True)


def boot(root):
    ios, work = exact_source(root), work_directory()
    require((work / "build.ready").is_file(), "No verified Simulator build; refusing to boot")
    uuid = read_uuid((work / "device.id").read_text(encoding="ascii"))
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
        elif phase == "preflight" and not rest:
            preflight(root, release)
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
