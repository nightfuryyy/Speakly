"""Validate the unsigned pre-SideStore transport without logging user data."""
import plistlib
import json
import hashlib
import sys
from pathlib import Path, PurePosixPath
from zipfile import ZipFile

file, version, number, sha = sys.argv[1:]
if not 0 < Path(file).stat().st_size <= 10_000_000:
    raise ValueError("Unexpected package size")
root = "Payload/Speakly.app/"
with ZipFile(file) as ipa:
    names = ipa.namelist()
    if len(names) != len(set(names)) or ipa.testzip():
        raise ValueError("Duplicate or corrupt ZIP entry")
    for name in names:
        if name in ("Payload/", root):
            continue
        path = PurePosixPath(name)
        if not name.startswith(root) or ".." in path.parts or any(
            part.startswith(".") or part in {"_CodeSignature", "private-media"} for part in path.parts
        ) or path.suffix.lower() in {
            ".mobileprovision", ".p8", ".p12", ".jsonl", ".mobiledevicepairing", ".log", ".dsym"
        }:
            raise ValueError("Unexpected package entry")
    info = plistlib.loads(ipa.read(root + "Info.plist"))
    expected = {"CFBundleShortVersionString": version, "CFBundleVersion": number,
                "SpeaklyCommit": sha, "CFBundleIdentifier": "com.nightfuryyy.speakly",
                "MinimumOSVersion": "17.0", "CFBundleExecutable": "Speakly"}
    if not all(info.get(k) == v for k, v in expected.items()):
        raise ValueError("Unexpected build identity or deployment target")
    if "iPhoneOS" not in info.get("CFBundleSupportedPlatforms", []):
        raise ValueError("Need a device build, not a simulator build")
    if ipa.getinfo(root + "Speakly").file_size < 10000 or not ipa.read(root + "PrivacyInfo.xcprivacy"):
        raise ValueError("Missing binary or privacy manifest")
    if not info.get("NSMicrophoneUsageDescription") or "NSAppTransportSecurity" in info:
        raise ValueError("Review microphone permission or transport settings")
    lesson = root + "Lesson/"
    manifest = json.loads(ipa.read(lesson + "content-manifest.json"))
    if manifest["scope"] != "subset" or manifest["counts"] != {"topics": 1, "lines": 8, "mp3": 8}:
        raise ValueError("Unexpected lesson scope")
    expected_files = {lesson + entry["path"] for entry in manifest["files"]}
    expected_files.add(lesson + "content-manifest.json")
    actual_files = {name for name in names if name.startswith(lesson) and not name.endswith("/")}
    if actual_files != expected_files or any(
        name.endswith(".mp3") and name not in expected_files for name in names
    ):
        raise ValueError("Unexpected audio or lesson data")
    for entry in manifest["files"]:
        data = ipa.read(lesson + entry["path"])
        if len(data) != entry["bytes"] or hashlib.sha256(data).hexdigest() != entry["sha256"]:
            raise ValueError("Packaged lesson differs from the manifest")
print("Validated unsigned device package", version, number)
