"""One iOS 27 fixture-free Release startup case. No artifacts or raw output."""
import json
import os
import plistlib
import re
import signal
import subprocess as sp
import sys
import tempfile
import time
from pathlib import Path
from uuid import UUID

APP_SHA = "0cec4856b557d89f9c494a3738acb24e925ee01a"
APP_TREE = "d9340fb785c2bb1235a852b4907dbdfad0154fc5"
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


def focused_spec(original):
    # Only change the disposable test project's source list and scheme.
    # Do not touch the application target or copy test sources into it.
    text = replace_once(original, "      - path: UITests\n",
                        "      - path: UITests/ProductionLaunchUITests.swift\n"
                        "      - path: UITests/FixtureUI.swift\n")
    text = replace_once(text, "        - SpeaklyPlaybackTests\n        - SpeaklyUITests\n",
                        "        - SpeaklyUITests\n")
    text = replace_once(text, "    test:\n      config: Debug\n", "    test:\n      config: Release\n")
    require(text.split("\n  SpeaklyPlaybackTests:")[0] == original.split("\n  SpeaklyPlaybackTests:")[0],
            "Application target did not remain byte-identical")
    return text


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
            if label == "Release application and startup-only test compilation":
                raw = log.read_text(encoding="utf-8", errors="replace")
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


def validate_test(events, summary, status):
    exact = "XCTest " + CLASS + "." + METHOD + ": "
    matches = [l.removeprefix(exact) for l in events if l.startswith(exact)]
    for event in matches:
        print(exact + event, flush=True)
    require(status == 0, "Cold-launch XCTest process did not pass")
    require(len(matches) == 2 and matches[0] == "started" and matches[1].startswith("passed"),
            "Did not observe one complete passing startup case")
    require(summary.get("passedTests") == 1 and summary.get("failedTests") == 0
            and not summary.get("skippedTests", 0) and not summary.get("expectedFailures", 0),
            "Unexpected XCTest summary; no startup pass reported")


def exact_source(root):
    require(os.environ.get("GITHUB_ACTIONS") == "true", "This lane requires a disposable hosted runner")
    require(sp.check_output(["git", "rev-parse", "HEAD"], cwd=root, env=ENV, text=True).strip() == APP_SHA
            and sp.check_output(["git", "rev-parse", "HEAD^{tree}"], cwd=root, env=ENV, text=True).strip() == APP_TREE,
            "Wrong application source")
    return root / "ios"


def work_directory():
    base = Path(ENV["RUNNER_TEMP"]).resolve(strict=True)
    path = base / "speakly-qa104-phased"
    require(not path.is_symlink(), "Invalid local QA state directory")
    return path


def read_uuid(text):
    value = str(UUID(text)).upper()
    require(value == text.upper(), "Noncanonical simulator id")
    return value


def readiness(root, xcodegen):
    ios = exact_source(root)
    work = work_directory()
    work.mkdir(mode=0o700)
    spec = ios / ".qa-release-cold-launch-104.yml"
    require(not spec.exists() and not spec.is_symlink(), "Ephemeral project path already exists")
    spec.write_text(focused_spec((ios / "project.yml").read_text(encoding="utf-8")), encoding="utf-8")
    try:
        bounded("Startup-only project generation", [str(xcodegen), "generate", "--spec", str(spec)],
                45, ios, work / "project.log")
    finally:
        spec.unlink(missing_ok=True)
    bounded("iOS 27 runtime availability", ["xcrun", "simctl", "list", "runtimes", "-j"],
            30, ios, work / "runtimes.json")
    require(any(r.get("identifier") == RUNTIME and r.get("isAvailable") is True
                for r in read_metadata(work / "runtimes.json")["runtimes"]),
            "Exact iOS 27.0 runtime is unavailable")
    bounded("Fresh iPhone 17 creation", ["xcrun", "simctl", "create", "Speakly QA 104", MODEL, RUNTIME],
            30, ios, work / "device-command.txt")
    uuid = read_uuid((work / "device-command.txt").read_text(encoding="utf-8").strip())
    (work / "device.id").write_text(uuid, encoding="ascii")
    bounded("Fresh iOS 27.0 Simulator boot", ["xcrun", "simctl", "bootstatus", uuid, "-b"],
            230, ios, work / "boot.log")
    (work / "boot.ready").touch(exist_ok=False)
    print("::notice::Fresh iPhone 17 Simulator booted on iOS 27.0", flush=True)


def xcode_options(work):
    require((work / "boot.ready").is_file(), "Readiness did not pass; refusing to build or run XCTest")
    uuid = read_uuid((work / "device.id").read_text(encoding="ascii"))
    return ["xcodebuild", "-project", "Speakly.xcodeproj", "-scheme", "Speakly",
            "-configuration", "Release", "-destination", "platform=iOS Simulator,arch=arm64,id=" + uuid,
            "-derivedDataPath", str(work / "derived"), "SPEAKLY_SHA=" + APP_SHA, "MARKETING_VERSION=0.2.2",
            "CURRENT_PROJECT_VERSION=104", "SWIFT_ACTIVE_COMPILATION_CONDITIONS=INSTALL_B"]


def verify_product(work):
    app = work / "derived/Build/Products/Release-iphonesimulator/Speakly.app"
    info = plistlib.loads((app / "Info.plist").read_bytes())
    require(info.get("SpeaklyCommit") == APP_SHA and info.get("CFBundleVersion") == "104"
            and info.get("CFBundleShortVersionString") == "0.2.2"
            and info.get("CFBundleIdentifier") == "com.nightfuryyy.speakly"
            and info.get("CFBundleSupportedPlatforms") == ["iPhoneSimulator"],
            "Release Simulator app identity did not match 104")
    binary = (app / "Speakly").read_bytes()
    require(b"-uiTesting" not in binary and b"-preflightSmoke" not in binary,
            "Release app contains fixture launch entry points")


def build(root):
    ios = exact_source(root)
    work = work_directory()
    bounded("Release application and startup-only test compilation", xcode_options(work)
            + ["build-for-testing", "-quiet"], 360, ios, work / "compile.log")
    verify_product(work)
    (work / "build.ready").touch(exist_ok=False)
    print("::notice::Exact 104 Release Simulator product compiled, not an IPA", flush=True)


def test(root):
    ios = exact_source(root)
    work = work_directory()
    require((work / "build.ready").is_file(), "Release build did not pass; refusing to run XCTest")
    verify_product(work)
    xcr = work / "startup.xcresult"
    test_log = work / "test.log"
    status = bounded("Two-cold-start XCTest",
                     xcode_options(work) + ["-only-testing:" + SELECTOR, "-resultBundlePath", str(xcr),
                                             "-test-timeouts-enabled", "YES", "-default-test-execution-time-allowance",
                                             "180", "-maximum-test-execution-time-allowance", "240",
                                             "-parallel-testing-enabled", "NO", "test-without-building"],
                     360, ios, test_log, inspect_failure=True)
    with test_log.open("rb") as raw:
        safe = sp.run([sys.executable, str(ios / "scripts/report-simulator.py"), "--stream"],
                      cwd=ios, env=ENV, stdin=raw, capture_output=True, text=True, timeout=30, check=True).stdout
    for line in safe.splitlines():
        if re.fullmatch(r"::error::XCTest ProductionLaunchUITests\.swift:\d+: [\w ()-]+", line):
            print(line, flush=True)
    require(xcr.exists(), "Cold-launch execution produced no result bundle")
    summary_path = work / "result.json"
    bounded("Read exact startup test counts", ["xcrun", "xcresulttool", "get", "test-results", "summary", "--path",
                                               str(xcr)], 30, ios, summary_path)
    validate_test(safe.splitlines(), read_metadata(summary_path), status)
    print("Verified: one selected case passed; two normal Release process starts on iPhone 17 Simulator/iOS 27.0.")
    print("Simulator evidence only; no physical-device stack behavior or live AI was tested.")


def cleanup(root):
    device = work_directory() / "device.id"
    if not device.is_file() or device.is_symlink():
        return
    simulator = read_uuid(device.read_text(encoding="ascii"))
    for operation in ("shutdown", "delete"):
        try:
            sp.run(["xcrun", "simctl", operation, simulator], cwd=root, env=ENV, timeout=25,
                   stdout=sp.DEVNULL, stderr=sp.DEVNULL)
        except sp.TimeoutExpired:
            print("::warning::Disposable simulator cleanup reached its time limit", flush=True)


if __name__ == "__main__":
    try:
        phase = sys.argv[1]
        root = Path(sys.argv[2]).resolve(strict=True)
        if phase == "readiness":
            readiness(root, Path(sys.argv[3]).resolve(strict=True))
        elif phase in ("build", "test", "cleanup"):
            {"build": build, "test": test, "cleanup": cleanup}[phase](root)
        else:
            raise PhaseError("Unknown QA phase")
    except PhaseError as error:
        sys.exit(str(error))
    except (OSError, ValueError, KeyError, sp.SubprocessError):
        sys.exit("Invalid local QA tooling, app product, or result metadata; no startup evidence")
