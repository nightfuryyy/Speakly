"""Exercise archive and simulator guards with fixtures only; no app is built here."""
from pathlib import Path
from tempfile import TemporaryDirectory
import json
import plistlib
import subprocess
import sys
import unittest
import zipfile

scripts = Path(__file__).resolve().parent
lesson = scripts.parent / "Generated/Lesson"
root = "Payload/Speakly.app/"


class BuildContract(unittest.TestCase):
    def check_archive(self, *, valid=False, info=None, extra=None):
        metadata = {"CFBundleShortVersionString": "0.2.0", "CFBundleVersion": "7",
                    "SpeaklyCommit": "fixture", "CFBundleIdentifier": "com.nightfuryyy.speakly",
                    "CFBundleExecutable": "Speakly", "CFBundleSupportedPlatforms": ["iPhoneOS"],
                    "MinimumOSVersion": "17.0", "NSMicrophoneUsageDescription": "Record",
                    "NSSpeechRecognitionUsageDescription": "On device"}
        metadata.update(info or {})
        files = {path.relative_to(lesson.parent).as_posix(): path.read_bytes()
                 for folder in ("Lesson", "Review", "Learning", "Pronunciation", "Media")
                 for path in (lesson.parent / folder).rglob("*") if path.is_file()}
        files.update({"Speakly": bytes(12000), "PrivacyInfo.xcprivacy": plistlib.dumps({}),
                      "Info.plist": plistlib.dumps(metadata)})
        files.update(extra or {})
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

    def test_allowed_layout(self):
        self.check_archive(valid=True)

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
        self.check_archive(extra={"Lesson/audio/cafe/0-2.mp3": b"changed"})
        self.check_archive(extra={"Lesson/content-manifest.json": b"{}"})
        self.check_archive(extra={"Review/index.json": b"{}"})
        self.check_archive(extra={"Learning/library.json": b"{}"})
        self.check_archive(extra={"Pronunciation/catalog.json": b"{}"})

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


if __name__ == "__main__":
    unittest.main()
