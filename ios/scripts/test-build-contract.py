"""Exercise archive and simulator guards with fixtures only; no app is built here."""
from pathlib import Path
from tempfile import TemporaryDirectory
import json
import os
import plistlib
import runpy
import shutil
import struct
import subprocess
import sys
import unittest
import zipfile
import zlib

scripts = Path(__file__).resolve().parent
lesson = scripts.parent / "Generated/Lesson"
root = "Payload/Speakly.app/"


class BuildContract(unittest.TestCase):
    def test_bundled_samples(self):
        from sample_bundle import assets
        folder = scripts.parent / "SampleAudio"
        files = assets(folder)
        catalog = json.loads((scripts.parent / "MicroVoca/phones.json").read_bytes())
        self.assertTrue(json.loads((folder / "index.json").read_bytes()).keys() <= catalog.keys())
        self.assertLessEqual(sum((folder / name).stat().st_size for name in files), 40_000_000)

    def test_voca_rejects_unexpected_resources_and_wrong_target(self):
        from voca_bundle import assets, MODELS, RESOURCES, REQUIRED
        with TemporaryDirectory() as temp:
            folder = Path(temp)
            for resource in RESOURCES:
                (folder / resource).write_text("fixture")
            for name in MODELS:
                for leaf in REQUIRED:
                    path = folder / (name + ".mlmodelc") / leaf
                    path.parent.mkdir(exist_ok=True, parents=True)
                    path.write_text("func main<ios17>()" if leaf == "model.mil" else "fixture")
            self.assertEqual(len(assets(folder)), len(RESOURCES) + len(MODELS) * len(REQUIRED))
            encoder = folder / "Encoder.mlmodelc"
            extra = encoder / "unexpected.bin"
            extra.write_bytes(b"extra")
            with self.assertRaises(ValueError):
                assets(folder)
            extra.unlink()
            mil = encoder / "model.mil"
            mil.write_text("func main<ios18>()")
            with self.assertRaises(ValueError):
                assets(folder)
            mil.write_text("func main<ios17>()")
            (encoder / "weights/weight.bin").write_bytes(bytes.fromhex("cffaedfe"))
            with self.assertRaises(ValueError):
                assets(folder)

    @staticmethod
    def png(side):
        def chunk(kind, body):
            return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
        header = struct.pack(">IIBBBBB", side, side, 8, 2, 0, 0, 0)
        pixels = (b"\0" + bytes((171, 67, 45)) * side) * side
        return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                + chunk(b"IDAT", zlib.compress(pixels)) + chunk(b"IEND", b""))

    @staticmethod
    def main_command(stack=8388608, entry=0x1000):
        return struct.pack("<IIQQ", 0x80000028, 24, entry, stack)

    def executable(self, *commands, count=None, size=None, cpu=0x0100000C):
        # In-memory metadata, not a runnable binary.
        commands = commands or (self.main_command(),)
        table = b"".join(commands)
        header = struct.pack("<8I", 0xFEEDFACF, cpu, 0, 2,
                             len(commands) if count is None else count,
                             len(table) if size is None else size, 0, 0)
        return (header + table).ljust(12000, b"\0")

    def check_archive(self, *, valid=False, info=None, extra=None, omit=(), reason=None):
        metadata = {"CFBundleShortVersionString": "0.2.0", "CFBundleVersion": "7",
                    "CFBundleIcons": {"CFBundlePrimaryIcon": {"CFBundleIconName": "AppIcon",
                                                               "CFBundleIconFiles": ["AppIcon60x60"]}},
                    "SpeaklyCommit": "fixture", "CFBundleIdentifier": "com.nightfuryyy.speakly",
                    "CFBundleExecutable": "Speakly", "CFBundleSupportedPlatforms": ["iPhoneOS"],
                    "MinimumOSVersion": "17.0", "NSMicrophoneUsageDescription": "Record",
                    "NSSpeechRecognitionUsageDescription": "On device"}
        metadata.update(info or {})
        files = {path.relative_to(lesson.parent).as_posix(): path.read_bytes()
                 for folder in ("Lesson", "Review", "Learning", "Pronunciation", "Media")
                 for path in (lesson.parent / folder).rglob("*") if path.is_file()}
        notice = "PronunciationReferenceNotice.txt"
        files[notice] = (scripts.parent / notice).read_bytes()
        design = scripts.parent / "Packages/SpeaklyKit/Sources/SpeaklyDesign"
        bundle = "SpeaklyKit_SpeaklyDesign.bundle/"
        files[bundle + "topic-progress-atlas.png"] = (design / "Resources/topic-progress-atlas.png").read_bytes()
        for name in ("Geist.ttf", "Geist-OFL.txt", "GeistMono.ttf", "GeistMono-OFL.txt",
                     "Newsreader.ttf", "Newsreader-OFL.txt", "README.md"):
            relative = "Typography/" + name
            files[bundle + relative] = (design / relative).read_bytes()
        files[bundle + "Info.plist"] = plistlib.dumps({"CFBundlePackageType": "BNDL"})
        files.update({"Speakly": self.executable(), "PrivacyInfo.xcprivacy": plistlib.dumps({}),
                      "Info.plist": plistlib.dumps(metadata), "Assets.car": b"fixture-catalog",
                      "AppIcon60x60@2x.png": self.png(120)})
        files.update(extra or {})
        for name in omit:
            del files[name]
        with TemporaryDirectory() as folder:
            archive = Path(folder) / "test.zip"
            with zipfile.ZipFile(archive, "w") as z:
                for name, body in files.items():
                    z.writestr(root + name, body)
            result = subprocess.run(
                [sys.executable, scripts / "verify-ipa.py", archive, "0.2.0", "7", "fixture"],
                capture_output=True, text=True, check=False)
            self.assertEqual(result.returncode == 0, valid, result.stderr)
            if not valid:
                self.assertIn("ValueError", result.stderr)
                if reason:
                    self.assertIn(reason, result.stderr)

    def test_main_thread_stack_flag_is_scoped_to_the_physical_iphone_app(self):
        config = (scripts.parent / "project.yml").read_text()
        target = config.split("targets:\n  Speakly:\n", 1)[1].split("  SpeaklyPlaybackTests:", 1)[0]
        base = target.split("    settings:\n      base:\n", 1)[1].split("      configs:", 1)[0]
        flag = '        "OTHER_LDFLAGS[sdk=iphoneos*]": "$(inherited) -Wl,-stack_size,0x800000"'
        self.assertIn(flag, base.splitlines())
        self.assertEqual(config.count("-stack_size"), 1)

    def test_device_main_stack_is_verified_in_the_executable_not_the_plist(self):
        uuid = struct.pack("<II16s", 0x1B, 24, bytes(16))
        self.check_archive(valid=True, extra={"Speakly": self.executable(uuid, self.main_command())})
        for stack in (0, 4194304, 8388609):
            with self.subTest(stack=stack):
                self.check_archive(extra={"Speakly": self.executable(self.main_command(stack))},
                                   reason="Unexpected LC_MAIN main-thread stack size")
        for commands in ((uuid, ), (self.main_command(), self.main_command()),
                         (struct.pack("<IIQ", 0x80000028, 16, 0x1000), )):
            self.check_archive(extra={"Speakly": self.executable(*commands)},
                               reason="Expected exactly one well-formed LC_MAIN command")
        self.check_archive(extra={"Speakly": self.executable(self.main_command(entry=16000))},
                           reason="Invalid LC_MAIN entry offset")
        self.check_archive(extra={"Speakly": self.executable(size=20000)},
                           reason="Invalid Mach-O load command table")
        self.check_archive(extra={"Speakly": self.executable(self.main_command(), uuid, count=1)},
                           reason="Invalid Mach-O load command table")
        self.check_archive(extra={"Speakly": self.executable(struct.pack("<II", 0x1B, 0), self.main_command())},
                           reason="Invalid Mach-O load command size")
        self.check_archive(extra={"Speakly": self.executable(cpu=0x01000007)},
                           reason="Expected a thin arm64 Mach-O executable")

    def test_allowed_layout(self):
        self.check_archive(valid=True)

    def test_package_requires_exact_pronunciation_attribution(self):
        notice = "PronunciationReferenceNotice.txt"
        self.check_archive(valid=True)
        self.check_archive(omit=(notice,), reason="Missing or altered pronunciation reference attribution")
        self.check_archive(extra={notice: b"replacement"}, reason="Missing or altered pronunciation reference attribution")
        self.check_archive(extra={"UnreviewedAttribution.txt": b"extra"}, reason="Unreviewed file outside the lesson")

    def test_wrong_device_or_permission(self):
        self.check_archive(info={"NSSpeechRecognitionUsageDescription": ""})
        self.check_archive(info={"CFBundleSupportedPlatforms": ["iPhoneSimulator"]})
        self.check_archive(info={"NSMicrophoneUsageDescription": ""})
        self.check_archive(info={"CFBundleVersion": "6"})

    def test_unapproved_files(self):
        self.check_archive(extra={"sample.log": b"mock"})
        self.check_archive(extra={"private-data.json": b"mock"})
        self.check_archive(extra={"../unexpected": b"mock"})

    def test_modified_content(self):
        self.check_archive(extra={"Lesson/audio/cafe/0-2.mp3": b"retired sample"},
                           reason="Unreviewed file outside the lesson")
        self.check_archive(extra={"Lesson/content-manifest.json": b"{}"})
        self.check_archive(extra={"Review/index.json": b"{}"})
        self.check_archive(extra={"Learning/library.json": b"{}"})
        self.check_archive(extra={"Pronunciation/catalog.json": b"{}"})

    def test_single_opaque_iphone_app_icon_belongs_to_app_target(self):
        ios = scripts.parent
        catalog = ios / "App/PracticeArt.xcassets"
        self.assertTrue((catalog / "SpeaklyCafeHero.imageset/Contents.json").is_file())
        app_icon = catalog / "AppIcon.appiconset"
        self.assertEqual(list((ios / "App").rglob("AppIcon.appiconset")), [app_icon])
        images = json.loads((app_icon / "Contents.json").read_text())["images"]
        self.assertEqual(images, [{"filename": "AppIcon-1024.png", "idiom": "universal",
                                   "platform": "ios", "size": "1024x1024"}])
        blob = (app_icon / images[0]["filename"]).read_bytes()
        self.assertEqual(blob[:8], b"\x89PNG\r\n\x1a\n")
        self.assertEqual(blob[12:16], b"IHDR")
        self.assertEqual(struct.unpack_from(">IIBB", blob, 16), (1024, 1024, 8, 2))  # RGB, not RGBA
        offset, kinds = 8, []
        while offset + 12 <= len(blob):
            kinds.append(blob[offset + 4:offset + 8])
            offset += 12 + int.from_bytes(blob[offset:offset + 4], "big")
        self.assertEqual(offset, len(blob))
        self.assertIn(b"IDAT", kinds)
        self.assertEqual(kinds[-1], b"IEND")
        self.assertNotIn(b"tRNS", kinds)  # no keyed transparency either
        config = (ios / "project.yml").read_text()
        target = config.split("targets:\n  Speakly:\n", 1)[1].split("  SpeaklyPlaybackTests:", 1)[0]
        self.assertIn("      - path: App\n", target)
        base = target.split("    settings:\n      base:\n", 1)[1].split("      configs:", 1)[0]
        self.assertIn("        ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon\n", base)
        self.assertEqual(config.count("ASSETCATALOG_COMPILER_APPICON_NAME"), 1)

    def test_device_package_requires_both_icon_metadata_and_image(self):
        name = "AppIcon60x60@2x.png"
        self.check_archive(info={"CFBundleIcons": {}}, reason="Missing iPhone primary AppIcon")
        invalid = [
            ({"CFBundleIconName": "OldIcon", "CFBundleIconFiles": ["AppIcon60x60"]}, "primary AppIcon"),
            ({"CFBundleIconName": "AppIcon"}, "primary iPhone icon filenames"),
            ({"CFBundleIconName": "AppIcon", "CFBundleIconFiles": ["wrong"]}, "primary iPhone icon filenames"),
        ]
        for primary, reason in invalid:
            self.check_archive(info={"CFBundleIcons": {"CFBundlePrimaryIcon": primary}}, reason=reason)
        self.check_archive(omit=(name,), reason="Missing packaged iPhone Home Screen icon PNG")
        self.check_archive(omit=("Assets.car",), reason="Missing compiled asset catalog")
        self.check_archive(extra={name: self.png(60)}, reason="Invalid packaged iPhone icon or dimensions")
        self.check_archive(extra={name: b"not a PNG"}, reason="Invalid packaged iPhone icon or dimensions")
        self.check_archive(extra={"AppIcon-unreviewed.png": self.png(60)}, reason="Unreviewed file")
        # @3x can be present instead of (or in addition to) @2x.
        self.check_archive(valid=True, omit=(name,), extra={"AppIcon60x60@3x.png": self.png(180)})

    def test_xcode27_one_compiled_legacy_companion_keeps_the_primary_iphone_icon_required(self):
        companion = "AppIcon76x76@2x~ipad.png"
        image = self.png(152)
        self.check_archive(valid=True, extra={companion: image})
        # Apple's CgBI preamble still uses ordinary PNG chunk integrity.
        cgbi = b"CgBI" + bytes(4)
        preamble = struct.pack(">I", 4) + cgbi + struct.pack(">I", zlib.crc32(cgbi))
        self.check_archive(valid=True, extra={companion: image[:8] + preamble + image[8:]})
        bad_crc = image[:-1] + bytes((image[-1] ^ 1,))
        for bad in (bad_crc, image[:33] + image[-12:], image + b"trailing data"):
            self.check_archive(extra={companion: bad}, reason="Invalid packaged iPhone icon")
        self.check_archive(extra={companion: self.png(76)}, reason="Invalid packaged iPhone icon")
        self.check_archive(extra={companion: b"not a PNG"}, reason="Invalid packaged iPhone icon")
        self.check_archive(extra={"AppIcon76x76@2x.png": self.png(152)}, reason="Unreviewed file")
        self.check_archive(extra={"AppIcon76x76@3x~ipad.png": self.png(228)}, reason="Unreviewed file")
        self.check_archive(omit=("AppIcon60x60@2x.png",), extra={companion: self.png(152)},
                           reason="Missing packaged iPhone Home Screen icon")

    def test_design_bundle_is_not_an_open_resources_allowlist(self):
        bundle = "SpeaklyKit_SpeaklyDesign.bundle/"
        self.check_archive(extra={bundle + "unexpected.png": b"invalid"})
        self.check_archive(extra={bundle + "topic-progress-atlas.png": bytes(512)})
        self.check_archive(extra={bundle + "Typography/Geist.ttf": bytes(512)})

    def test_simulator_selection(self):
        def simulate(version, requested='26-5'):
            source = {"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-" + version: [
                {"name": "iPad", "isAvailable": True, "udid": "wrong-type"},
                {"name": "iPhone", "isAvailable": False, "udid": "offline"},
                {"name": "iPhone", "isAvailable": True, "udid": "available"}]}}
            return subprocess.run([sys.executable, scripts / "select-simulator.py", requested],
                                  input=json.dumps(source), text=True, capture_output=True, check=False)
        self.assertEqual(simulate("26-5").stdout.strip(), "available")
        self.assertEqual(simulate("26-2", "26-2").stdout.strip(), "available")
        self.assertNotEqual(simulate("26-2", "26-5").returncode, 0)
        self.assertNotEqual(simulate("26-4", "26-4").returncode, 0)

    def test_simulator_priority_is_order_independent(self):
        phones = [{"name": "iPhone " + name, "isAvailable": True, "udid": name}
                  for name in ["16", "17 Pro", "Air"]]
        narrow = phones + [{"name": "iPhone 17e", "isAvailable": True, "udid": "17e"}]
        for version, available, expected in [("26-2", narrow, "17 Pro"),
                                             ("26-5", narrow, "17e"),
                                             ("26-5", phones, "17 Pro")]:
            for order in [available, available[::-1]]:
                devices = {"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-" + version: order}}
                result = subprocess.run([sys.executable, scripts / "select-simulator.py", version],
                                        input=json.dumps(devices), text=True, capture_output=True, check=True)
                self.assertEqual(result.stdout.strip(), expected)

    def test_sanitized_simulator_progress(self):
        log = "\n".join([
            "Test Case '-[SpeaklyUITests.StudyTests testOfflineLoopAndResume]' started.",
            "Test Case '-[SpeaklyUITests.StudyTests testOfflineLoopAndResume]' passed (3.098 seconds).",
            "/ios/UITests/StudyTests.swift:25: error: XCTAssertTrue failed - secret-context",
            "/ios/UITests/StudyTests.swift:26: error: Failed to launch: Timed out while waiting for accessibility: secret-context",
            "Test Case '-[SpeaklyUITests.StudyTests testLocalSecret]' failed (2.566 seconds).",
            "Test Case '-[SpeaklyUITests.SecretTests testOfflineLoopAndResume]' failed (2.566 seconds).",
            "◇ Test voiceFailuresAndCancellationNeverUnlockAnswers() started.",
            "✔ Test voiceFailuresAndCancellationNeverUnlockAnswers() passed after 0.013 seconds.",
            "✔ Test mySecret() passed after 0.013 seconds.",
            "SPEAKLY_W16:temporary",
            "SPEAKLY_W16:temporary secret",
            "debug ::warning::secret",
        ])
        result = subprocess.run([sys.executable, scripts / "report-simulator.py", "--stream"],
                                input=log, text=True, capture_output=True, env={}, check=True)
        self.assertIn("testOfflineLoopAndResume: started", result.stdout)
        self.assertIn("testOfflineLoopAndResume: passed (3.098 seconds)", result.stdout)
        self.assertIn("voiceFailuresAndCancellationNeverUnlockAnswers: passed after 0.013 seconds", result.stdout)
        self.assertIn("StudyTests.swift:25: XCTAssertTrue", result.stdout)
        self.assertIn("StudyTests.swift:26: Timed out (accessibility handshake)", result.stdout)
        self.assertEqual(result.stdout.count("SPEAKLY_W16:temporary"), 1)
        self.assertNotIn("secret", result.stdout.lower())

    def test_diagnostics_are_exact_and_cannot_satisfy_the_complete_gate(self):
        with TemporaryDirectory() as folder:
            root = Path(folder)
            local = root / "scripts"
            local.mkdir()
            for name in ("ci.sh", "select-simulator.py", "report-simulator.py"):
                shutil.copyfile(scripts / name, local / name)
            source = root / "UITests"
            source.mkdir()
            # 28 prior successes, 1 prior failure, 1 new. No previously successful case is selected.
            (source / "Cases.swift").write_text("\n".join(f"func testID{i}() {{}}" for i in range(30)))
            prior = [f"Cases/testID{i}" for i in range(28)]
            plan = {"commit": "a" * 40, "run": 5, "passed": prior,
                    "failed": ["Cases/testID28"]}
            marker = root / "ci-focused.json"
            marker.write_text(json.dumps(plan))
            for command, code in {
                "xcrun": """#!/bin/bash
case "$1:$2" in
    simctl:list) echo '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-26-2":[{"name":"iPhone","udid":"ok","isAvailable":true}]}}';;
    xcresulttool:get) echo '{"passedTests":2,"failedTests":0}' ;;
    *) exit 2;;
esac""",
                "xcodebuild": """#!/bin/bash
[[ "$*" == *test-without-building* ]] || exit 3
mkdir -p "$RUNNER_TEMP/Speakly.xcresult"
for item in "$@"; do
  if [[ "$item" == -only-testing:* ]]; then
    echo "$item" >> "$RUNNER_TEMP/args"
    echo "Test Case '-[UITests.Cases ${item##*/}]' passed (0.123 seconds)."
  fi
done"""
            }.items():
                mock = root / command
                mock.write_text(code)
                mock.chmod(0o700)
            env = {"PATH": folder + os.pathsep + os.environ["PATH"], "RUNNER_TEMP": folder,
                   "GITHUB_SHA": "fixture", "GITHUB_RUN_NUMBER": "1", "SPEAKLY_SIM_RUNTIME": "26-2"}

            def run(phase):
                return subprocess.run(["bash", local / "ci.sh", phase], capture_output=True, text=True, env=env)

            result = run("focused")
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("Focused diagnostics only: 2 passed", result.stdout)
            self.assertEqual((root / "args").read_text().splitlines(),
                             ["-only-testing:SpeaklyUITests/Cases/testID" + n for n in ("28", "29")])
            self.assertNotEqual(run("simulator").returncode, 0)  # full gate ignores the marker
            forged = "Test Case '-[UITests.Cases testID0]' passed (0.1 seconds).\n" * 2
            bad = subprocess.run([sys.executable, local / "report-simulator.py", "--focus-stream"],
                                 input=forged, capture_output=True, text=True, env=env)
            self.assertNotEqual(bad.returncode, 0)
            for invalid in (["Cases/testID0"], ["Cases/testID28"] * 2, ["-skip-testing:SpeaklyUITests"]):
                marker.write_text(json.dumps({**plan, "failed": invalid}))
                self.assertNotEqual(run("focused").returncode, 0)
            marker.unlink()
            self.assertNotEqual(run("focused").returncode, 0)

    def test_simulator_gate_with_synthetic_runner(self):
        # Exercise the same shell entry point as Actions without invoking Apple tools.
        with TemporaryDirectory() as folder:
            root = Path(folder)
            for command, code in {
                "xcrun": '''#!/bin/bash
case "$1:$2" in
    simctl:list) echo '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-26-2":[{"name":"iPhone 17 Pro","udid":"stub","isAvailable":true}]}}';;
    simctl:bootstatus) echo "raw boot details" >&2; exit "$BOOT_CODE";;
    simctl:install) [[ "$4" == */Debug-iphonesimulator/Speakly.app ]];;
    simctl:get_app_container) echo "$RUNNER_TEMP";;
    simctl:launch)
        [[ "$4" == com.nightfuryyy.speakly && "$5 $6 $7" == "-uiTesting -preflightSmoke -fixtureRun" ]] || exit 98
        [[ "$8" =~ ^[A-F0-9-]{36}$ ]] || exit 97
        mkdir -p "$RUNNER_TEMP/tmp"
        printf ready > "$RUNNER_TEMP/tmp/speakly-ready-$8"
        exit "$BUILD_CODE";;
    simctl:terminate)
        [[ "$4" == com.nightfuryyy.speakly ]] || exit 96
        echo terminate >> "$RUNNER_TEMP/smoke-calls"
        exit "$TERMINATE_CODE";;
    simctl:uninstall)
        [[ "$4" == com.nightfuryyy.speakly ]] || exit 96
        echo uninstall >> "$RUNNER_TEMP/smoke-calls"
        exit "$UNINSTALL_CODE";;
    xcresulttool:get) echo "$SUMMARY";;
    *) exit 99;;
esac''',
                "xcodebuild": '''#!/bin/bash
echo "do-not-publish-secret"
if [[ "$*" == *test-without-building* && "$BUNDLE" == yes ]]; then
    mkdir -p "$RUNNER_TEMP/Speakly.xcresult"
fi
exit "$BUILD_CODE"'''
            }.items():
                mock = root / command
                mock.write_text(code)
                mock.chmod(0o700)

            methods, _ = runpy.run_path(str(scripts / "report-simulator.py"))["catalog"]()
            self.assertGreaterEqual(len(methods), 30)

            calls = root / "smoke-calls"

            def run(*, phase="simulator", boot=0, build=0, bundle="yes",
                    hosted=False, terminate=0, uninstall=0, **summary):
                calls.unlink(missing_ok=True)
                encoded = json.dumps({"passedTests": len(methods), "failedTests": 0, **summary})
                env = {"PATH": folder + os.pathsep + os.environ["PATH"], "RUNNER_TEMP": folder,
                       "GITHUB_SHA": "fixture", "GITHUB_RUN_NUMBER": "1", "SPEAKLY_SIM_RUNTIME": "26-2",
                       "SUMMARY": encoded, "BUILD_CODE": str(build), "BOOT_CODE": str(boot), "BUNDLE": bundle,
                       "GITHUB_ACTIONS": "true", "RUNNER_ENVIRONMENT": "github-hosted" if hosted else "self-hosted",
                       "TERMINATE_CODE": str(terminate), "UNINSTALL_CODE": str(uninstall)}
                result = subprocess.run(["bash", scripts / "ci.sh", phase], capture_output=True, text=True, env=env)
                if phase == "simulator":
                    self.assertNotIn("secret", (result.stdout + result.stderr).lower())
                if phase == "compile":
                    self.assertNotIn("raw boot details", result.stdout + result.stderr)
                    self.assertIn("App and test compilation alone:", result.stdout)
                    if boot:
                        self.assertIn("::error::Simulator failed to boot", result.stderr)
                    else:
                        self.assertIn("Simulator boot alone:", result.stdout)
                return result.returncode

            self.assertEqual(run(phase="smoke"), 0)
            self.assertEqual(calls.read_text().splitlines(), ["terminate"])
            self.assertEqual(run(phase="smoke", hosted=True), 0)
            self.assertEqual(calls.read_text().splitlines(), ["terminate", "uninstall"])
            for failed_phase in ({"build": 1}, {"terminate": 65}, {"uninstall": 65}):
                self.assertNotEqual(run(phase="smoke", hosted=True, **failed_phase), 0)
                self.assertEqual(calls.read_text().splitlines()[-1], "uninstall")
            self.assertEqual(run(phase="compile"), 0)
            self.assertNotEqual(run(phase="compile", boot=1), 0)
            self.assertEqual(run(phase="compile", build=65), 65)
            self.assertNotEqual(run(bundle="no"), 0)
            self.assertEqual(run(), 0)
            self.assertEqual(run(build=65, failedTests=1, testFailures=[{"testName": "secret"}]), 65)
            self.assertNotEqual(run(passedTests=len(methods) - 1), 0)
            self.assertNotEqual(run(failedTests=1), 0)
            self.assertNotEqual(run(skippedTests=1), 0)
            self.assertNotEqual(run(expectedFailures=1), 0)
            self.assertNotEqual(run(passedTests="secret"), 0)


if __name__ == "__main__":
    unittest.main()
