import json
from pathlib import Path
import runpy
import struct
import tempfile
import unittest
import zlib

subject = runpy.run_path(str(Path(__file__).with_name("ui-parity-qa.py")))
selection, verify, select = [subject[x] for x in ("selection", "verify_focused", "select_images")]
identity = subject["CAPTURE"]
names = subject["NAMES"]


def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))


def fixture():
    header = struct.pack(">IIBBBBB", 375, 667, 8, 0, 0, 0, 0)
    return subject["PNG_MAGIC"] + chunk(b"IHDR", header) + chunk(b"tEXt", b"unsafe\x00not retained") + \
        chunk(b"IDAT", zlib.compress(bytes(376 * 667))) + chunk(b"IEND", b"")


class ParityGuard(unittest.TestCase):
    def test_full_has_no_selector_or_extra_lane(self):
        self.assertEqual(selection({"mode": "full"}, set()), [{"stage": "final", "lane": "standard", "take": True}])
        with self.assertRaises(ValueError):
            selection({"mode": "full", "only": []}, set())

    def test_release_smoke_requires_exact_launch_identity_and_never_takes_screenshots(self):
        production = subject["PRODUCTION_LAUNCH"]
        self.assertEqual(selection({"mode": "release-smoke"}, {identity, production}),
                         [{"stage": "startup", "lane": "release-ios27", "take": False}])
        with self.assertRaises(ValueError):
            selection({"mode": "release-smoke"}, {identity})
        with self.assertRaises(ValueError):
            selection({"mode": "release-smoke", "only": [identity]}, {identity, production})
        with self.assertRaises(ValueError):
            selection({"mode": "focused", "lanes": ["release-ios27"], "only": [production], "before": False},
                      {production})

    def test_focus_only_known_methods_with_valid_lanes(self):
        data = {"mode": "focused", "lanes": ["compact-light"], "only": [identity], "before": True}
        self.assertEqual([x["stage"] for x in selection(data, {identity})], ["candidate", "before"])
        for bad in [{"only": []}, {"only": ["-skip-testing:anything"]}, {"only": [identity, identity]},
                    {"lanes": ["iPad"]}, {"before": "yes"}]:
            with self.assertRaises(ValueError):
                selection({**data, **bad}, {identity})

    def test_lane_overrides_are_bounded_and_leave_all_methods_exercised(self):
        flow = "FixtureTests/testRealFlow"
        data = {"mode": "focused", "lanes": ["compact-light", "large-light"], "only": [identity, flow],
                "before": False, "lane_only": {"large-light": [identity]}}
        plan = selection(data, {identity, flow})
        self.assertEqual(plan, [{"stage": "candidate", "lane": "compact-light", "take": True},
                               {"stage": "candidate", "lane": "large-light", "take": True}])
        self.assertEqual(subject["selectors_for"](data, "large-light"), [identity])
        self.assertEqual(subject["selectors_for"](data, "compact-light"), [identity, flow])
        for invalid in [{"compact-dark-ax": [identity]}, {"large-light": []},
                        {"large-light": ["Other/testOutside"]}, {"large-light": [identity, identity]},
                        {"compact-light": [identity], "large-light": [identity]}]:
            with self.assertRaises(ValueError):
                selection({**data, "lane_only": invalid}, {identity, flow})

    def test_exact_test_results_not_just_a_green_xcode_exit(self):
        ok = {"passedTests": 1, "failedTests": 0}
        log = "XCTest " + identity.replace("/", ".") + ": passed (2.0 seconds)\n"
        verify(log, ok, [identity])
        for line, result in [("", ok), (log * 2, ok), (log, {**ok, "skippedTests": 1}), (log, {**ok, "failedTests": 1})]:
            with self.assertRaises(ValueError):
                verify(line, result, [identity])

    def test_export_requires_one_exact_capture_pass_even_when_other_cases_fail(self):
        capture = "XCTest " + identity.replace("/", ".") + ": "
        start, passed = capture + "started\n", capture + "passed (2.0 seconds)\n"
        failed = capture + "failed (1.0 seconds)\n"
        unrelated = "XCTest Other.testBad: failed (2.0 seconds)\n"
        eligible = subject["capture_passed"]
        self.assertTrue(eligible(start + unrelated + passed))
        for bad in [start, passed, start + failed, start + failed + start + passed,
                    start + passed + passed, start + capture + "skipped\n",
                    (start + passed).replace("VisualParityUITests.", "Other.")]:
            self.assertFalse(eligible(bad))

    def test_named_snapshots_only_no_unrelated_results_or_metadata(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            source = root / "xcresult-export"
            source.mkdir()
            png = fixture()
            rows = []
            for name in names:
                (source / (name + ".png")).write_bytes(png)
                rows.append({"suggestedHumanReadableName": "speakly-parity-" + name + "_0_ABC.png",
                             "exportedFileName": name + ".png"})
            rows.append({"suggestedHumanReadableName": "automatic screenshot", "exportedFileName": "private.txt"})
            (source / "manifest.json").write_text(json.dumps([{"testIdentifier": identity + "()",
                                                               "attachments": rows}]))
            out = root / "out"
            select(source, out)
            self.assertEqual({x.stem for x in out.iterdir()}, names)
            for x in out.iterdir():
                self.assertNotIn(b"unsafe", x.read_bytes())
            rows[0]["exportedFileName"] = "../outside.png"
            (source / "manifest.json").write_text(json.dumps([{"testIdentifier": identity + "()", "attachments": rows}]))
            with self.assertRaises(ValueError):
                select(source, root / "rejected")
            self.assertFalse((root / "rejected").exists())

    def test_missing_or_wrong_class_never_emits_partial_public_evidence(self):
        with tempfile.TemporaryDirectory() as temp:
            p = Path(temp)
            for case in [identity, "Other/testCaptureBundledRootsAndAssistant"]:
                (p / "manifest.json").write_text(json.dumps([{"testIdentifier": case, "attachments": []}]))
                with self.assertRaises(ValueError):
                    select(p, p / "out")
                self.assertFalse((p / "out").exists())


if __name__ == "__main__":
    unittest.main()
