"""Validate the unsigned pre-SideStore transport without logging user data."""
import plistlib
import json
import hashlib
import sys
import stat
import re
import struct
import zlib
from pathlib import Path, PurePosixPath
from zipfile import ZipFile


MAIN_STACK_BYTES = 8 * 1024 * 1024


def require_device_main_stack(binary):
    # Read only: mach_header_64 and entry_point_command from Apple's loader.h.
    # A project flag alone is insufficient: check the linked device executable.
    header = struct.Struct("<8I")
    if len(binary) < header.size:
        raise ValueError("Truncated Mach-O executable header")
    magic, cpu, _, kind, count, size, _, _ = header.unpack_from(binary)
    if (magic, cpu, kind) != (0xFEEDFACF, 0x0100000C, 2):
        raise ValueError("Expected a thin arm64 Mach-O executable")
    cursor, end = header.size, header.size + size
    if end > len(binary) or count > size // 8:
        raise ValueError("Invalid Mach-O load command table")
    main_stack = None
    for _ in range(count):
        if cursor + 8 > end:
            raise ValueError("Invalid Mach-O load command table")
        command, length = struct.unpack_from("<II", binary, cursor)
        if length < 8 or length % 8 or cursor + length > end:
            raise ValueError("Invalid Mach-O load command size")
        if command == 0x80000028:  # LC_MAIN | LC_REQ_DYLD
            if length != 24 or main_stack is not None:
                raise ValueError("Expected exactly one well-formed LC_MAIN command")
            entry, main_stack = struct.unpack_from("<QQ", binary, cursor + 8)
            if not entry or entry >= len(binary):
                raise ValueError("Invalid LC_MAIN entry offset")
        cursor += length
    if cursor != end:
        raise ValueError("Invalid Mach-O load command table")
    if main_stack is None:
        raise ValueError("Expected exactly one well-formed LC_MAIN command")
    if main_stack != MAIN_STACK_BYTES:
        raise ValueError("Unexpected LC_MAIN main-thread stack size; expected 8388608 bytes")
    return main_stack


def require_square_icon(ipa, member, pixels):
    reason = "Invalid packaged iPhone icon or dimensions"
    if not 0 < ipa.getinfo(member).file_size <= 200_000:
        raise ValueError(reason)
    blob = ipa.read(member)
    if not blob.startswith(b"\x89PNG\r\n\x1a\n"):
        raise ValueError(reason)
    offset, kinds, image_bytes = 8, [], 0
    while offset + 12 <= len(blob):
        length, kind = struct.unpack_from(">I4s", blob, offset)
        end = offset + 12 + length
        if end > len(blob) or zlib.crc32(blob[offset + 4:end - 4]) != struct.unpack_from(">I", blob, end - 4)[0]:
            raise ValueError(reason)
        kinds.append(kind)
        if kind == b"IHDR":
            if length != 13 or struct.unpack_from(">II", blob, offset + 8) != (pixels, pixels):
                raise ValueError(reason)
        elif kind == b"IDAT":
            image_bytes += length
        elif kind == b"IEND" and length:
            raise ValueError(reason)
        offset = end
    # CgBI may be the first chunk in Apple's optimized device PNG. Still
    # require the same header, bounded image data, CRCs and exact end marker.
    legal_header = kinds[:1] == [b"IHDR"] or kinds[:2] == [b"CgBI", b"IHDR"]
    if (offset != len(blob) or not legal_header or kinds.count(b"IHDR") != 1
            or kinds.count(b"CgBI") != int(kinds[:1] == [b"CgBI"])
            or kinds[-1:] != [b"IEND"] or kinds.count(b"IEND") != 1 or not image_bytes):
        raise ValueError(reason)


def home_icon_files(ipa, root, info):
    # Xcode merges actool's partial Info.plist into the app; check the result, not the source plist.
    icons = info.get("CFBundleIcons")
    primary = icons.get("CFBundlePrimaryIcon") if isinstance(icons, dict) else None
    if not isinstance(primary, dict) or primary.get("CFBundleIconName") != "AppIcon":
        raise ValueError("Missing iPhone primary AppIcon")
    stems = primary.get("CFBundleIconFiles")
    points = {f"AppIcon{side}x{side}": side for side in (20, 29, 40, 60)}
    if (not isinstance(stems, list) or "AppIcon60x60" not in stems or
            any(not isinstance(stem, str) or stem not in points for stem in stems)):
        raise ValueError("Unexpected primary iPhone icon filenames")
    names = set(ipa.namelist())
    catalog = root + "Assets.car"
    if catalog not in names or not ipa.getinfo(catalog).file_size:
        raise ValueError("Missing compiled asset catalog")

    # In this iPhone-only, unthinned device IPA actool also emits a named 60pt fallback.
    # Other scales may live in Assets.car. Do not wildcard-allow unrelated PNGs.
    found = set()
    home = False
    for stem in stems:
        for scale in (2, 3):
            for suffix in ("", "~iphone"):
                name = f"{stem}@{scale}x{suffix}.png"
                if root + name not in names:
                    continue
                require_square_icon(ipa, root + name, points[stem] * scale)
                home |= points[stem] == 60
                found.add(name)
    if not home:
        raise ValueError("Missing packaged iPhone Home Screen icon PNG")
    # Xcode 27's universal AppIcon emits this one additional legacy companion
    # in an unthinned iPhone-only archive (device run 50485942392).
    companion = "AppIcon76x76@2x~ipad.png"
    if root + companion in names:
        require_square_icon(ipa, root + companion, 152)
        found.add(companion)
    return found


def report_rejection(kind, value, trace):
    # Job logs need a sign-in; an annotation shows why the package was rejected.
    if issubclass(kind, ValueError):
        print(f"::error::IPA check: {value}", flush=True)
    sys.__excepthook__(kind, value, trace)


sys.excepthook = report_rejection
file, version, number, sha = sys.argv[1:]
sample_assets = {}
if sha != "fixture":
    from sample_bundle import assets as sample_files
    folder = Path(__file__).resolve().parents[1] / "SampleAudio"
    sample_assets = {"SampleAudio/" + name: folder / name for name in sample_files(folder)}
# Keep the existing limits for all other resources.
sample_bytes = sum(path.stat().st_size for path in sample_assets.values())
if sample_bytes > 40_000_000:
    raise ValueError("Recording budget exceeded")
if not 0 < Path(file).stat().st_size <= 100_000_000 + sample_bytes:
    raise ValueError("Unexpected package size")
root = "Payload/Speakly.app/"
with ZipFile(file) as ipa:
    names = ipa.namelist()
    if any(stat.S_ISLNK(info.external_attr >> 16) for info in ipa.infolist()):
        raise ValueError("Unexpected symbolic link")
    if sum(entry.file_size for entry in ipa.infolist()) > 140_000_000 + sample_bytes:
        raise ValueError("Unexpected expanded size")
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
    icon_files = home_icon_files(ipa, root, info)
    if ipa.getinfo(root + "Speakly").file_size < 10000 or not ipa.read(root + "PrivacyInfo.xcprivacy"):
        raise ValueError("Missing binary or privacy manifest")
    stack_bytes = require_device_main_stack(ipa.read(root + "Speakly"))
    if not info.get("NSMicrophoneUsageDescription") or "NSAppTransportSecurity" in info:
        raise ValueError("Review microphone permission or transport settings")
    if not info.get("NSSpeechRecognitionUsageDescription"):
        raise ValueError("Missing on-device Speech usage description")
    lesson = root + "Lesson/"
    source = Path(__file__).resolve().parents[1] / "Generated/Lesson"
    encoded = ipa.read(lesson + "content-manifest.json")
    if encoded != (source / "content-manifest.json").read_bytes():
        raise ValueError("Packaged manifest differs from reviewed content")
    manifest = json.loads(encoded)
    if manifest["scope"] != "subset" or manifest["counts"] != {"topics": 1, "lines": 8, "mp3": 0}:
        raise ValueError("Unexpected lesson scope")
    expected_files = {lesson + entry["path"] for entry in manifest["files"]}
    expected_files.add(lesson + "content-manifest.json")
    actual_files = {name for name in names if name.startswith(lesson) and not name.endswith("/")}
    allowed_app = {"Speakly", "Info.plist", "PkgInfo", "PrivacyInfo.xcprivacy",
                   "en.lproj/InfoPlist.strings", "vi.lproj/InfoPlist.strings", "Assets.car"} | icon_files
    # This single attribution is an explicit app resource, not a general
    # allowance for text files. Require exactly its reviewed source bytes.
    notice = "PronunciationReferenceNotice.txt"
    original_notice = source.parents[1] / notice
    if (original_notice.is_symlink() or not original_notice.is_file()
            or not 0 < original_notice.stat().st_size <= 65536
            or root + notice not in names or ipa.read(root + notice) != original_notice.read_bytes()):
        raise ValueError("Missing or altered pronunciation reference attribution")
    allowed_app.add(notice)
    # Only the source-controlled design atlas, typefaces and their notices.
    # SwiftPM bundle metadata may exist; unrelated archives/sidecars may not.
    design_bundle = "SpeaklyKit_SpeaklyDesign.bundle/"
    design_source = source.parents[1] / "Packages/SpeaklyKit/Sources/SpeaklyDesign"
    design_names = {"topic-progress-atlas.png": "Resources/topic-progress-atlas.png",
                    **{name: name for name in (
                        "Typography/Geist.ttf", "Typography/Geist-OFL.txt",
                        "Typography/GeistMono.ttf", "Typography/GeistMono-OFL.txt",
                        "Typography/Newsreader.ttf", "Typography/Newsreader-OFL.txt", "Typography/README.md"
                    )}}
    for name, path in design_names.items():
        original = design_source / path
        entry = root + design_bundle + name
        if original.is_symlink() or not original.is_file() or entry not in names or ipa.read(entry) != original.read_bytes():
            raise ValueError("Missing or altered design resource")
        allowed_app.add(design_bundle + name)
    plist = root + design_bundle + "Info.plist"
    if plist in names:
        if ipa.getinfo(plist).file_size > 32768 or not isinstance(plistlib.loads(ipa.read(plist)), dict):
            raise ValueError("Invalid design bundle metadata")
        allowed_app.add(design_bundle + "Info.plist")
    if sha != "fixture":
        for entry, original in sample_assets.items():
            if root + entry not in names or ipa.read(root + entry) != original.read_bytes():
                raise ValueError("Missing or altered sample audio")
            allowed_app.add(entry)
        # Folder reference: byte-for-byte output from the local Core ML compiler.
        voca = source.parent / "MicroVoca"
        from voca_bundle import assets
        for asset in assets(voca):
            original = (source.parents[1] / "MicroVoca" if "/" not in asset else voca) / asset
            entry = "MicroVoca/" + asset
            if (original.is_symlink() or not original.is_file() or root + entry not in names
                    or ipa.read(root + entry) != original.read_bytes()):
                raise ValueError("Missing or altered Micro Voca asset")
            allowed_app.add(entry)
        for name in ("index.html", "engine.js", "wasm.js", "bundle.js", "model.js", "notice.txt"):
            relative = "Phonemes/" + name
            original = source.parent / relative
            if (original.is_symlink() or not original.is_file() or root + relative not in names
                    or ipa.read(root + relative) != original.read_bytes()):
                raise ValueError("Missing or altered local scorer")
            allowed_app.add(relative)
    # Byte-for-byte copies of the reviewed, generated text projections only.
    for path in ("Review/index.json", "Learning/library.json", "Learning/manifest.json",
                 "Pronunciation/catalog.json", "Pronunciation/content-manifest.json",
                 "Media/library.json", "Media/manifest.json"):
        original = source.parent / path
        if (original.is_symlink() or not original.is_file() or root + path not in names
                or ipa.read(root + path) != original.read_bytes()):
            raise ValueError("Missing or altered offline projection")
        allowed_app.add(path)
    # Xcode writes App Intents (Siri/Shortcuts) metadata here: flat, small, generated data only.
    # Generated data only: bounded size, no executables, no path escapes.
    # Siri phrase models from AppShortcutsProvider: <lang>.lproj/nlu.appintents/<generated file>.
    intents = root + "Metadata.appintents/"
    phrase_models = re.compile(re.escape(root) + r"(en|vi)\.lproj/nlu\.appintents/[A-Za-z0-9._-]+")
    intents_total = 0
    for name in names:
        if (name.startswith(intents) or phrase_models.fullmatch(name)) and not name.endswith("/"):
            leaf = name.removeprefix(intents) if name.startswith(intents) else name.removeprefix(root)
            size = ipa.getinfo(name).file_size
            intents_total += size
            head = ipa.read(name)[:4]
            if (".." in leaf.split("/") or size > 4_194_304 or intents_total > 8_388_608
                    or head in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe")):
                raise ValueError(f"Unexpected App Intents metadata: {leaf[:120]}")
            print(f"App Intents metadata: {leaf[:120]} ({size} bytes)")
            allowed_app.add(name.removeprefix(root))
    unreviewed = sorted(name.removeprefix(root) for name in names
                        if not name.endswith("/") and name not in expected_files
                        and name.removeprefix(root) not in allowed_app)
    if unreviewed:
        listed = ", ".join(item[:100] for item in unreviewed[:8])
        raise ValueError(f"Unreviewed file outside the lesson ({len(unreviewed)}): {listed}")
    if actual_files != expected_files or any(
        name.endswith(".mp3") and name not in expected_files for name in names
    ):
        raise ValueError("Unexpected audio or lesson data")
    for entry in manifest["files"]:
        data = ipa.read(lesson + entry["path"])
        if len(data) != entry["bytes"] or hashlib.sha256(data).hexdigest() != entry["sha256"]:
            raise ValueError("Packaged lesson differs from the manifest")
print(f"Validated arm64 Mach-O LC_MAIN main-thread stack size: {stack_bytes} bytes (8 MiB)")
print("Validated unsigned device package", version, number)
