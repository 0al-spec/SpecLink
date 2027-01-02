"""Offline rejection checks for the player CI driver."""

import io
from pathlib import Path
import runpy
import unittest
from xml.etree import ElementTree as ET


player = runpy.run_path(str(Path(__file__).with_name("check-player-example.py")))


class PlayerChecks(unittest.TestCase):
    def test_a_later_match_cannot_replace_the_first_observation(self):
        output = player["EXPECTED"]
        for first in ("0", "unknown"):
            changed = output.replace(f"first={first} later=42000", "first=42000 later=42000")
            with self.subTest(first=first), self.assertRaises(ValueError):
                player["check_output"](changed)

    def test_design_cannot_move_to_another_target(self):
        targets = [
            dict(name="Current", type="executable", path=".", sources=["Current.swift"]),
            dict(name="Unexpected", path="Sources", sources=["../Target.swift"]),
        ]
        with self.assertRaisesRegex(ValueError, "Target.swift"):
            player["check_sources"](dict(targets=targets))
        targets[1] = dict(name="PlayerResumeTests", path="Tests", sources=["Resume.swift"])
        with self.assertRaisesRegex(ValueError, "scenario generation plugin"):
            player["check_sources"](dict(targets=targets))

    def test_empty_incomplete_skipped_and_repeated_reports_are_refused(self):
        suite = ET.Element("testsuite")

        def reject(reason):
            with self.assertRaisesRegex(ValueError, reason):
                player["check_tests"](io.BytesIO(ET.tostring(suite)))

        reject("Missing")
        for group, methods in player["REQUIRED"].items():
            for method in methods:
                if method != "reviewedLoss()":
                    ET.SubElement(suite, "testcase", classname=group, name=method)
        reject("reviewedLoss")
        case = ET.SubElement(suite, "testcase", classname="PlayerResumeTests.ReviewedResumeTests", name="reviewedLoss()")
        ET.SubElement(case, "skipped")
        reject("Unsuccessful")
        case.remove(case[0])
        suite.append(case)
        reject("Duplicate")


if __name__ == "__main__":
    unittest.main()
