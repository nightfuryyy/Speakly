"""Local synthetic negative checks. Never write a CI result or real learner data."""
from pathlib import Path
import runpy
import tempfile
import unittest

scripts = Path(__file__).resolve().parent
cov = runpy.run_path(str(scripts / "check-functional-coverage.py"))


class CoverageGuard(unittest.TestCase):
    def test_cannot_replace_or_repeat_missing_tests(self):
        expected = {"U": {"first", "second"}}
        cases = {"testUI": "ExampleTests.testUI", "audio": "audio"}
        units = ["✔ Test first() passed after 0.01 seconds.", "✔ Test second() passed after 0.01 seconds."]
        simulator = ["XCTest ExampleTests.testUI: passed (2.10 seconds)", "Swift Testing audio: passed after 0.04 seconds"]
        cov["verify"](units, simulator, expected, cases)
        for core, ui in [(units, simulator[:1]), (units[:1], simulator), (units[:1] * 2, simulator),
                         (units, simulator + simulator), (units, [simulator[0].replace("Example", "Other"), simulator[1]]),
                         (units, [simulator[0].replace("passed", "failed")] + simulator),
                         (units + [units[0].replace("passed", "skipped")], simulator)]:
            with self.assertRaises(ValueError):
                cov["verify"](core, ui, expected, cases)

    def test_row_and_source_drift_are_rejected(self):
        expected, _ = cov["inventory"]()
        spec = cov["DOC"] / "parity-acceptance.md"
        source = cov["DOC"] / "test-coverage.md"
        rows, _ = cov["entries"](source, spec, expected)
        self.assertEqual(len(rows), 78)
        with self.assertRaises(ValueError):
            cov["entries"](source, spec, {**expected, "Mã": expected["Mã"] | {"NewScreen"}})
        with self.assertRaises(ValueError):
            cov["entries"](source, spec, {**expected, "S": expected["S"] | {"testNewCase"}})
        with tempfile.TemporaryDirectory() as tmp:
            altered = Path(tmp) / "coverage.md"
            before, section = source.read_text(encoding="utf-8").split("### W34 ·", 1)
            prefix, rest = section.split("- S: ", 1)
            altered.write_text(before + "### W34 ·" + prefix + "- S: —\n" + rest.split("\n", 1)[1],
                               encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "W34: missing required S"):
                cov["entries"](altered, spec, expected)
            altered.write_text(source.read_text(encoding="utf-8").replace("### W01 ·", "### W02 ·"), encoding="utf-8")
            with self.assertRaises(ValueError):
                cov["entries"](altered, spec, expected)


if __name__ == "__main__":
    unittest.main()
