"""Validate the unsigned pre-SideStore transport without logging user data."""
import plistlib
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
print("Validated unsigned device package", version, number)
