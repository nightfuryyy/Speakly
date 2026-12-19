"""Separate-branch, synthetic-only Simulator diagnostics; never run packaging or raw uploads."""
import argparse
import collections
import json
import os
from pathlib import Path
import re
import struct
import subprocess as sp
import sys
import tempfile
import zlib

REPO = Path(__file__).resolve().parents[2]
BASE = "7781a18af8ca78f6b88271684cfe3ed612b93bea"
SCOPE = REPO / ".github/speakly-visual-qa.json"
CAPTURE = "VisualParityUITests/testCaptureBundledRootsAndAssistant"
PRODUCTION_LAUNCH = "ProductionLaunchUITests/testProductionAppColdLaunchAndRelaunchShowBundledToday"
RELEASE_LANE = "release-ios27"
RELEASE_RUNTIME = "com.apple.CoreSimulator.SimRuntime.iOS-27-0"
NAMES = {"today", "library", "review", "progress", "advanced", "assistant"}
LANES = {
    "compact-light": ("iPhone SE (3rd generation)", "light", "large"),
    "large-light": ("iPhone 17 Pro Max", "light", "large"),
    "compact-dark-ax": ("iPhone SE (3rd generation)", "dark", "accessibility-extra-large"),
}
RUNTIME = "com.apple.CoreSimulator.SimRuntime.iOS-26-2"
QA_ONLY = {".github/speakly-visual-qa.json", ".github/workflows/ios-visual-qa.yml",
           "ios/scripts/ui-parity-qa.py", "ios/scripts/test-ui-parity-qa.py"}
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"


def require(flag, message):
    if not flag:
        raise ValueError(message)


def cases():
    return {p.stem + "/" + m for p in (REPO / "ios/UITests").glob("*.swift")
            for m in re.findall(r"(?m)^\s*func (test\w+)\(", p.read_text(), re.ASCII)}


def selectors_for(data, lane):
    return data.get("lane_only", {}).get(lane, data["only"])


def selection(data, known):
    require(isinstance(data, dict), "Invalid QA scope")
    if data == {"mode": "release-smoke"}:
        require(PRODUCTION_LAUNCH in known, "Missing production launch test")
        return [{"stage": "startup", "lane": RELEASE_LANE, "take": False}]
    if data == {"mode": "full"}:
        return [{"stage": "final", "lane": "standard", "take": True}]
    required = {"mode", "lanes", "only", "before"}
    require(set(data) in (required, required | {"lane_only"}) and data["mode"] == "focused",
            "Expected focused selectors or a single unfiltered full run")
    lanes, only = data["lanes"], data["only"]
    require(isinstance(lanes, list) and 0 < len(lanes) <= len(LANES)
            and all(isinstance(x, str) and x in LANES for x in lanes) and len(set(lanes)) == len(lanes),
            "Invalid or duplicate viewport")
    require(isinstance(only, list) and 0 < len(only) <= 32
            and all(isinstance(x, str) and x in known for x in only) and len(set(only)) == len(only),
            "Expected exact named UI cases (no globs or shell input)")
    require(type(data["before"]) is bool, "before must be explicit")
    overrides = data.get("lane_only", {})
    require(isinstance(overrides, dict) and set(overrides) <= set(lanes), "Unknown lane override")
    for selected in overrides.values():
        require(isinstance(selected, list) and 0 < len(selected) <= len(only)
                and all(isinstance(name, str) and name in only for name in selected)
                and len(set(selected)) == len(selected), "Lane selectors must be an exact subset")
    exercised = {name for lane in lanes for name in selectors_for(data, lane)}
    require(exercised == set(only), "At least one configured lane must exercise every named method")
    rows = [{"stage": "candidate", "lane": lane, "take": CAPTURE in selectors_for(data, lane)} for lane in lanes]
    if data["before"]:
        rows.append({"stage": "before", "lane": "compact-light", "take": True})
    return rows


def config():
    require(not SCOPE.is_symlink() and SCOPE.stat().st_size <= 8192, "Invalid scope file")
    return json.loads(SCOPE.read_text())


def run(*args, **kwargs):
    return sp.run(list(map(str, args)), check=True, **kwargs)


def result(*args):
    return run(*args, stdout=sp.PIPE, text=True).stdout.strip()


def content_commit(candidate):
    # Worktrees may have different HEADs solely because QA adds its orchestration files.
    # Compare every tracked path + mode + object, including all app, test and asset inputs.
    def tree(folder):
        raw = sp.check_output(["git", "-C", str(folder), "ls-tree", "-r", "-z", "HEAD"])
        return {name: obj for row in raw.rstrip(b"\x00").split(b"\x00")
                for obj, name in [row.split(b"\t", 1)] if name.decode("utf-8") not in QA_ONLY}
    require(tree(REPO) == tree(candidate), "QA is not testing the published candidate tree")
    sha = result("git", "-C", candidate, "rev-parse", "HEAD")
    require(re.fullmatch("[0-9a-f]{40}", sha), "Invalid implementation SHA")
    return sha


def provision(lane):
    release = lane == RELEASE_LANE
    runtime, version = (RELEASE_RUNTIME, "27.0") if release else (RUNTIME, "26.2")
    model, style, size = ("iPhone 17", "light", "large") if release else LANES[lane]
    devices = json.loads(result("xcrun", "simctl", "list", "devices", "available", "-j"))["devices"]
    require(runtime in devices, f"Pinned iOS {version} runtime unavailable")
    found = [d for d in devices[runtime] if d["isAvailable"] and d["name"] == model]
    if found and not release:
        uuid = sorted(d["udid"] for d in found)[0]
    else:
        # Production launch starts with no installed app, preferences or user data.
        choices = json.loads(result("xcrun", "simctl", "list", "devicetypes", "-j"))["devicetypes"]
        ids = [d["identifier"] for d in choices if d["name"] == model]
        require(len(ids) == 1, "Required model unavailable, do not silently substitute")
        uuid = result("xcrun", "simctl", "create", "Speakly QA " + lane, ids[0], runtime)
    require(re.fullmatch("[A-Fa-f0-9-]{36}", uuid), "Unexpected simulator identifier")
    run("xcrun", "simctl", "bootstatus", uuid, "-b", timeout=360, stdout=sp.DEVNULL)
    run("xcrun", "simctl", "ui", uuid, "appearance", style)
    run("xcrun", "simctl", "ui", uuid, "content_size", size)
    run("xcrun", "simctl", "status_bar", uuid, "override", "--time", "9:41",
        "--batteryState", "charged", "--batteryLevel", "100")
    print(f"Configured {model}, iOS {version}, {style}, system text: {size}", flush=True)
    return uuid


def verify_focused(log, summary, selected):
    completed = [a + "/" + b for a, b in re.findall(r"(?m)^XCTest (\w+)\.(test\w+): passed\b", log)]
    require(collections.Counter(completed) == collections.Counter(selected),
            "The selected Simulator identities did not each pass exactly once")
    require(summary.get("passedTests") == len(selected) and summary.get("failedTests") == 0
            and not summary.get("skippedTests", 0) and not summary.get("expectedFailures", 0),
            "Unexpected Simulator count, failure or skip")


def capture_passed(log):
    exact = re.escape(CAPTURE.replace("/", "."))
    events = re.findall(r"(?m)^XCTest " + exact + r": ([a-z-]+)\b", log)
    # One complete passing attempt only, not a start, skip, failure or retry.
    return events == ["started", "passed"]


def focused(root, stage, lane):
    data = config()
    require(any(row["stage"] == stage and row["lane"] == lane for row in selection(data, cases())),
            "Lane not enabled by QA scope")
    if stage == "startup":
        selected = [PRODUCTION_LAUNCH]
    elif stage == "before":
        selected = [CAPTURE]
    else:
        selected = selectors_for(data, lane)
    configuration = "Release" if stage == "startup" else "Debug"
    if stage == "before":
        require(result("git", "-C", root, "rev-parse", "HEAD") == BASE, "Wrong before source")
    ios = root / "ios"
    temp = Path(os.environ["RUNNER_TEMP"])
    # Hosted, isolated test image only. An external keyboard would hide the software
    # keyboard and make a keyboard-occlusion assertion meaningless.
    run("defaults", "write", "com.apple.iphonesimulator", "ConnectHardwareKeyboard", "-bool", "false")
    udid = provision(lane)
    dd, bundle = temp / "visual-derived", temp / "visual.xcresult"
    opts = ["xcodebuild", "-project", "Speakly.xcodeproj", "-scheme", "Speakly", "-configuration", configuration,
            "-destination", "platform=iOS Simulator,arch=arm64,id=" + udid, "-derivedDataPath", str(dd),
            "SPEAKLY_SHA=" + (BASE if stage == "before" else os.environ["APP_SHA"])]
    run(*opts, "build-for-testing", "-quiet", cwd=ios)
    product = dd / f"Build/Products/{configuration}-iphonesimulator/Speakly.app"
    if stage == "startup":
        executable = (product / "Speakly").read_bytes()
        require(b"-uiTesting" not in executable and b"-preflightSmoke" not in executable,
                "Release startup gate must not contain fixture entry points")
    else:
        run(sys.executable, ios / "scripts/smoke-simulator.py", udid, product)
    opts += ["-resultBundlePath", str(bundle), "-test-timeouts-enabled", "YES",
             "-default-test-execution-time-allowance", "180", "-maximum-test-execution-time-allowance", "240",
             "-parallel-testing-enabled", "NO"]
    opts += ["-only-testing:SpeaklyUITests/" + item for item in selected]
    # No unfiltered stdout, failure description, .xcresult, recording or system screenshot is uploaded.
    with sp.Popen(opts + ["test-without-building"], cwd=ios, stdout=sp.PIPE, stderr=sp.STDOUT) as build:
        safe = run(sys.executable, REPO / "ios/scripts/report-simulator.py", "--stream",
                   stdin=build.stdout, stdout=sp.PIPE, text=True).stdout
        build.stdout.close()
        print(safe, end="", flush=True)
        (temp / "visual-simulator.log").write_text(safe)
        require(build.wait() == 0, "XCTest failed")
    summary = json.loads(result("xcrun", "xcresulttool", "get", "test-results", "summary", "--path", bundle))
    verify_focused(safe, summary, selected)
    print(f"{stage}/{lane}: exactly {len(selected)} {configuration} Simulator cases passed")


def safe_png(data):
    require(20 < len(data) < 16_000_000 and data.startswith(PNG_MAGIC), "Invalid screenshot")
    offset, keep, tags = len(PNG_MAGIC), [], []
    while offset + 12 <= len(data):
        length = struct.unpack(">I", data[offset:offset+4])[0]
        end = offset + 12 + length
        require(end <= len(data), "Truncated screenshot")
        tag = data[offset+4:offset+8]
        body = data[offset+8:end-4]
        require(zlib.crc32(tag + body) == struct.unpack(">I", data[end-4:end])[0], "Invalid PNG chunk")
        tags.append(tag)
        if tag == b"IHDR":
            require(length == 13, "Invalid image header")
            width, height = struct.unpack(">II", body[:8])
            require(320 <= width <= 2000 and width < height <= 4000, "Expected portrait phone screenshot")
        # Don't transport text, EXIF, local paths, profiles, or unrelated ancillary data.
        if tag in (b"IHDR", b"IDAT", b"PLTE", b"tRNS", b"sRGB", b"gAMA", b"cHRM", b"IEND"):
            keep.append(data[offset:end])
        offset = end
    require(offset == len(data) and tags[:1] == [b"IHDR"] and tags[-1:] == [b"IEND"]
            and tags.count(b"IHDR") == 1 and tags.count(b"IEND") == 1 and b"IDAT" in tags,
            "Incomplete screenshot")
    return PNG_MAGIC + b"".join(keep)


def select_images(source, out):
    manifest = json.loads((source / "manifest.json").read_text())
    require(isinstance(manifest, list), "Unknown XCResult attachment manifest")
    picked = {}
    for case in manifest:
        if case.get("testIdentifier", "").split(".")[-1].removesuffix("()") != CAPTURE:
            continue
        for img in case.get("attachments", []):
            label = img.get("suggestedHumanReadableName", "")
            # Xcode may append a uniqueness/timestamp suffix to a developer-supplied name.
            match = re.fullmatch(r"speakly-parity-(today|library|review|progress|advanced|assistant)(?:\.png)?(?:[_ ][A-Za-z0-9_. -]*)?(?:\.png)?", label)
            if not match or img.get("isAssociatedWithFailure"):
                continue
            name, filename = match[1], img.get("exportedFileName", "")
            require(isinstance(filename, str) and Path(filename).name == filename and filename not in ("", ".", ".."),
                    "Invalid screenshot filename")
            file = source / filename
            require(not file.is_symlink() and file.is_file() and file.stat().st_size < 16_000_000
                    and name not in picked, "Invalid or duplicate named attachment")
            picked[name] = safe_png(file.read_bytes())
    require(picked.keys() == NAMES, "Expected exactly the six explicit clean-state screenshots")
    out.mkdir(exist_ok=False)
    for name, data in picked.items():
        (out / (name + ".png")).write_bytes(data)


def main():
    parser = argparse.ArgumentParser()
    modes = parser.add_subparsers(dest="mode", required=True)
    modes.add_parser("plan")
    source = modes.add_parser("source")
    source.add_argument("candidate", type=Path)
    test = modes.add_parser("run")
    test.add_argument("root", type=Path)
    test.add_argument("stage", choices=["candidate", "before", "startup"])
    test.add_argument("lane", choices=[*LANES, RELEASE_LANE])
    export = modes.add_parser("export")
    export.add_argument("bundle", type=Path)
    export.add_argument("output", type=Path)
    export.add_argument("test_log", type=Path)
    args = parser.parse_args()
    if args.mode == "plan":
        print(json.dumps({"include": selection(config(), cases())}, separators=(",", ":")))
    elif args.mode == "source":
        print(content_commit(args.candidate.resolve()))
    elif args.mode == "run":
        focused(args.root.resolve(), args.stage, args.lane)
    else:
        if (not args.bundle.is_dir() or not args.test_log.is_file()
                or not capture_passed(args.test_log.read_text())):
            print("No proven complete synthetic screenshot case; no artifact.")
            return
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            run("xcrun", "xcresulttool", "export", "attachments", "--path", args.bundle, "--output-path", folder,
                stdout=sp.DEVNULL)
            select_images(folder, args.output)


if __name__ == "__main__":
    main()
