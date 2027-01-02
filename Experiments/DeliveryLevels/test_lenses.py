"""Synthetic collection and offline replay through the real delivery-report. No GUI or player launch."""

import argparse
from copy import deepcopy
import io
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
from uuid import uuid4

import argument_check
import collect
import lenses
import pilot
from test_argument_check import fixture_arguments
from test_pilot import simulated

REPORTER = None


class Lenses(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.evidence = self.root / "evidence"
        self.evidence.mkdir()
        self.projection = self.evidence / pilot.FILENAME
        self.arguments = self.root / "arguments.json"
        feature, passport = pilot.inputs()
        binaries = {}
        for key in collect.FLAGS:
            path = self.root / key
            path.write_bytes(key.encode())
            path.chmod(0o700)
            binaries[key] = path
        with patch.object(collect, "launch", side_effect=simulated):
            self.history = collect.capture("1" * 40, binaries, feature, passport, pilot.POLICY_PIN)
        self.tests = fixture_arguments(self.history)

    def save(self):
        raw = collect.encode(self.history)
        tests = collect.encode(self.tests)
        self.projection.write_bytes(raw)
        self.arguments.write_bytes(tests)
        return collect.digest(raw), collect.digest(tests)

    def replay(self, pins):
        return lenses.replay(self.evidence, pins[0], self.arguments, pins[1], REPORTER)

    def cli(self, pins):
        return subprocess.run([sys.executable, "-B", Path(lenses.__file__), "replay", "--evidence", self.evidence,
                               "--digest", pins[0], "--arguments", self.arguments, "--arguments-digest", pins[1],
                               "--reporter", REPORTER], capture_output=True, timeout=60)

    def test_same_authorized_bytes_without_playback_or_raw_identifiers(self):
        pins = self.save()
        originals = (self.projection.read_bytes(), self.arguments.read_bytes())
        with patch.object(collect, "launch", side_effect=AssertionError), patch.object(pilot, "build", side_effect=AssertionError), \
                patch.object(argument_check, "collect_arguments", side_effect=AssertionError):
            view = self.replay(pins)
        result = self.cli(pins)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, collect.encode(view))
        self.assertEqual((self.projection.read_bytes(), self.arguments.read_bytes()), originals)
        self.assertEqual([view["projectionDigest"], view["testDigest"]], list(pins))
        self.assertEqual([row["id"] for row in view["activations"]], [name for name, _, _ in collect.PLAN])
        regression, rollback = view["activations"][-2:]
        self.assertEqual(regression["verification"]["status"], "passed")
        self.assertEqual(regression["outcome"], "violated")
        self.assertEqual(rollback["outcome"], "matched")
        self.assertNotEqual(regression["operation"], rollback["operation"])
        self.assertNotEqual(rollback["operation"], view["activations"][1]["operation"])
        for record in self.history["activations"]:
            self.assertNotIn(record["scope"]["activation"].encode(), result.stdout)
            if "run" in record:
                for key in ("session", "operation"):
                    self.assertNotIn(record["run"][key].encode(), result.stdout)
        for token in (b"clip-a", b"marker", b"presentedTime", str(self.root).encode(),
                      self.tests["captures"][1]["normal"]["operation"].encode()):
            self.assertNotIn(token, result.stdout)

    def test_collection_keeps_the_argument_file_separate_and_checks_the_new_sources(self):
        args = SimpleNamespace(work=self.root / "work", scratch_path=self.root / "scratch",
                               cache_path=self.root / "cache", source="1" * 40)

        def install(profile, cache, product, flags):
            profile.mkdir()
            binary = profile / product
            if product == collect.REPORTER:
                shutil.copy(REPORTER, binary)
            else:
                binary.write_bytes(profile.name.encode())
                binary.chmod(0o700)
            return binary

        with patch.object(pilot, "build", side_effect=install), patch.object(pilot, "check_source"), \
                patch.object(collect, "check_source") as guard, patch.object(collect, "launch", side_effect=simulated), \
                patch.object(argument_check, "collect_arguments", side_effect=lambda data, _: fixture_arguments(data)), \
                patch.object(sys, "stderr", new_callable=io.StringIO) as log:
            view = lenses.capture(args)
        private = args.work / "arguments.json"
        retained = args.work / "evidence"
        witness = retained / pilot.FILENAME
        pins = json.loads(log.getvalue())
        self.assertEqual(pins, dict(digest=collect.digest(witness.read_bytes()), argumentsDigest=collect.digest(private.read_bytes())))
        self.assertEqual(private.stat().st_mode & 0o777, 0o600)
        self.assertEqual(list(retained.iterdir()), [witness])
        self.assertEqual(view, lenses.replay(retained, pins["digest"], private, pins["argumentsDigest"], REPORTER))
        self.assertIn("Experiments/DeliveryLevels/lenses.py", guard.call_args.kwargs["additional_inputs"])
        self.assertIn("Experiments/DeliveryLevels/argument_check.py", guard.call_args.kwargs["additional_inputs"])

    def test_both_external_pins_are_required_even_for_valid_json(self):
        pins = self.save()
        for changed in (pins[::-1], (pins[0], collect.digest(b"foreign")), (collect.digest(b"foreign"), pins[1])):
            with self.subTest(pins=changed), patch.object(pilot, "replay", side_effect=AssertionError):
                with self.assertRaises(ValueError):
                    self.replay(changed)
        self.arguments.write_bytes(self.arguments.read_bytes() + b" ")
        with self.assertRaises(ValueError):
            self.replay((pins[0], collect.digest(self.arguments.read_bytes())))
        self.arguments.unlink()
        self.arguments.symlink_to(self.projection)
        with self.assertRaises((OSError, ValueError)):
            self.replay((pins[0], pins[0]))

    def test_replay_verifies_snapshots_even_if_named_inputs_change(self):
        pins = self.save()
        original = pilot.replay

        def change_inputs(*args):
            self.projection.write_bytes(b"changed")
            self.arguments.write_bytes(b"changed")
            return original(*args)

        with patch.object(pilot, "replay", side_effect=change_inputs):
            view = self.replay(pins)
        self.assertEqual((view["projectionDigest"], view["testDigest"]), pins)

    def test_restricted_failures_are_silent_even_when_the_caller_repins_them(self):
        original = self.history
        for field in ("operation", "media", "marker", "unknown", "test"):
            self.history = deepcopy(original)
            run = self.history["activations"][3]["run"]
            secret = "private-" + str(uuid4())
            if field == "operation":
                secret = self.history["activations"][1]["run"]["operation"]
                run["observations"][-1]["operation"] = secret
            elif field == "unknown":
                run["hidden"] = secret
            elif field in ("media", "marker"):
                run["observations"][-1][field] = secret
            self.tests = fixture_arguments(self.history)
            if field == "test":
                self.tests["captures"][0]["normal"]["media"] = secret
            with self.subTest(field=field):
                result = self.cli(self.save())
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout, b"")
                for token in (secret, run["operation"], run["scope"]["activation"], str(self.root)):
                    self.assertNotIn(token.encode(), result.stderr)

    def test_a_missing_command_is_independent_of_the_control_and_first_frame(self):
        events = self.history["activations"][3]["run"]["observations"]
        events[:] = [event for event in events if event["kind"] != "command"]
        self.tests = fixture_arguments(self.history)
        row = self.replay(self.save())["activations"][3]
        self.assertNotIn("inputMS", row)
        self.assertEqual(row["firstGap"], "L6")
        self.assertEqual(row["firstMS"], 0)
        self.assertEqual(row["outcome"], "violated")
        self.assertEqual(row["verification"]["status"], "passed")

    def test_other_video_is_reported_only_as_a_negative_comparison(self):
        events = self.history["activations"][3]["run"]["observations"]
        first = next(item for item in events if item["kind"] == "first")
        first.update(media="clip-b", positionMS=42_000, marker=f"{(21 << 10) | 420:016b}")
        self.tests = fixture_arguments(self.history)
        result = self.cli(self.save())
        self.assertEqual(result.returncode, 0, result.stderr)
        row = json.loads(result.stdout)["activations"][3]
        self.assertEqual((row["sameVideo"], row["firstMS"], row["outcome"]), (False, 42_000, "violated"))
        self.assertNotIn(b"clip-b", result.stdout)

    def test_reviewed_sources_are_required_offline(self):
        pins = self.save()
        for pin in ("NODE_PIN", "PASSPORT_PIN", "SYMBOL_PIN"):
            with self.subTest(pin=pin), patch.object(lenses, pin, collect.digest(b"foreign")), self.assertRaises(ValueError):
                self.replay(pins)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reporter", type=Path, required=True)
    REPORTER = parser.parse_args().reporter.resolve(strict=True)
    unittest.main(argv=[__file__])
