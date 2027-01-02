"""Exercise the collector with synthetic children and a real Swift delivery-report."""

import argparse
from copy import deepcopy
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch
from uuid import uuid4

import collect
import pilot

REPORT = None


def simulated(program, attempt):
    scope = attempt["scope"]
    operation = str(uuid4())
    witnesses = []

    def record(kind, **payload):
        witnesses.append(dict(kind=kind, operation=operation, scope=scope, at=collect.milliseconds(), **payload))

    def frame(kind, ms, time):
        record(kind, media=attempt["media"], positionMS=ms, marker=f"{(42 << 10) | (ms // 100):016b}",
               presentedTime=time)

    record("launch")
    record("flag")
    if scope["enabled"]:
        record("exposure")
        record("execution", media=attempt["media"], positionMS=42_000)
        record("command", media=attempt["media"], positionMS=42_000)
        record("enginePlaying")
        if scope["configuration"] == "A":
            frame("first", 42_000, 1.25)
        else:
            frame("first", 0, 1.25)
            frame("later", 42_000, 1.50)
    return dict(scope=scope, session=str(uuid4()), operation=operation, observations=witnesses)


class Pilot(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.evidence = Path(directory.name)
        self.file = self.evidence / pilot.FILENAME
        self.installed = {}
        for key in collect.FLAGS:
            binary = self.evidence / key
            binary.write_bytes(key.encode())
            binary.chmod(0o700)
            self.installed[key] = binary
        self.feature, self.passport = pilot.inputs()

    def snapshot(self):
        with patch.object(collect, "launch", side_effect=simulated) as launched:
            projection = collect.capture("1" * 40, self.installed, self.feature, self.passport, pilot.POLICY_PIN)
        self.assertEqual([call.args[0] for call in launched.call_args_list],
                         [self.installed[key] for key in ("A", "B", "B", "A")])
        for binary in self.installed.values():
            binary.unlink()
        self.file.write_bytes(collect.encode(projection))
        return projection

    def test_replay_has_no_player_or_build_and_preserves_history(self):
        projection = self.snapshot()
        original = self.file.read_bytes()
        with patch.object(collect, "launch", side_effect=AssertionError), patch.object(pilot, "build", side_effect=AssertionError):
            summary = pilot.replay(self.evidence, collect.digest(original), REPORT)
        self.assertEqual(self.file.read_bytes(), original)
        self.assertEqual([row["scope"] for row in summary["report"]["activations"]],
                         [row["scope"] for row in projection["activations"]])
        controls = summary["derivedControls"]
        self.assertEqual(controls["missingExposure"]["firstGap"], "L5")
        self.assertEqual(controls["excludedExposure"]["levels"][5]["state"], "inapplicable")
        self.assertEqual(controls["missingFirst"]["outcome"], "unknown")
        self.assertEqual(controls["commandOnly"]["firstGap"], "L7")
        self.assertTrue(all(row["asPlanned"] for row in summary["scenarios"].values()))
        self.assertEqual(controls["staleA1"], "rejected")

    def test_pinned_flags_survive_changed_local_build_defaults(self):
        original = self.snapshot()
        expected = collect.digest(self.file.read_bytes())
        with patch.dict(collect.FLAGS, {"A": ["-c", "debug"], "B": []}):
            result = pilot.replay(self.evidence, expected, REPORT)
        self.assertEqual(result["provenance"]["configurations"], {
            "A": ["-c", "release"], "B": ["-c", "release", "-Xswiftc", "-DREGRESS_START"]
        })
        original["builds"][1]["flags"] = ["-c", "release"]
        self.file.write_bytes(collect.encode(original))
        with self.assertRaises(ValueError):
            pilot.replay(self.evidence, collect.digest(self.file.read_bytes()), REPORT)

    def test_replay_rejects_swaps_unapproved_fields_and_altered_selection(self):
        original = self.snapshot()
        expected = collect.digest(self.file.read_bytes())
        for name in ("foreignDigest", "policy", "stale", "extra", "duplicate", "selection"):
            changed = deepcopy(original)
            rows = changed["activations"]
            if name == "policy":
                changed["policyDigest"] = "sha256:" + "0" * 64
            elif name == "stale":
                rows[4]["run"] = rows[1]["run"]
            elif name == "extra":
                rows[3]["run"]["raw"] = "unapproved"
            elif name == "selection":
                rows[3]["attempt"]["apiMS"] = 0
            data = collect.encode(changed)
            if name == "duplicate":
                data = b'{"schemaVersion":1,' + data[1:]
            self.file.write_bytes(data)
            with self.subTest(name=name), self.assertRaises(ValueError):
                pin = "sha256:" + "0" * 64 if name == "foreignDigest" else collect.digest(data)
                pilot.replay(self.evidence, pin, REPORT)
        self.file.write_text("{}")
        with self.assertRaisesRegex(ValueError, "digest mismatch"):
            pilot.replay(self.evidence, expected, REPORT)
        self.file.write_bytes(collect.encode(original))
        (self.evidence / "extra.json").write_text("{}")
        with self.assertRaisesRegex(ValueError, "only"):
            pilot.replay(self.evidence, expected, REPORT)

    def test_an_unknown_engine_or_missing_first_frame_remains_replayable(self):
        original = self.snapshot()
        for removed, gap in [({"first"}, "L8"), ({"enginePlaying", "first", "later"}, "L7")]:
            changed = deepcopy(original)
            witnesses = changed["activations"][3]["run"]["observations"]
            witnesses[:] = [item for item in witnesses if item["kind"] not in removed]
            self.file.write_bytes(collect.encode(changed))
            with self.subTest(gap=gap):
                report = pilot.replay(self.evidence, collect.digest(self.file.read_bytes()), REPORT)
                self.assertEqual(report["scenarios"]["B1"], dict(asPlanned=False, firstGap=gap, outcome="unknown"))

    def test_a_late_repair_and_correct_command_are_demonstration_conditions_only(self):
        original = self.snapshot()
        _, normal, _, regression, restored = original["activations"]
        for record, event, field, value, planned in [
            (normal, "first", "positionMS", 42_100, True),
            (restored, "first", "positionMS", 41_500, True),
            (normal, "command", "positionMS", 0, False),
            (restored, "execution", "positionMS", 0, False),
            (regression, "execution", "positionMS", 0, False),
            (regression, "command", "positionMS", 0, False),
            (regression, "first", "media", "clip-b", False),
            (regression, "later", "media", "clip-b", False),
            (regression, "later", "positionMS", 42_500, True),
            (regression, "later", "positionMS", 42_600, False),
        ]:
            changed = deepcopy(original)
            row = changed["activations"][original["activations"].index(record)]
            observations = row["run"]["observations"]
            item = next(x for x in observations if x["kind"] == event)
            item[field] = value
            if event in ("first", "later"):
                tag = 42 if item["media"] == "clip-a" else 21
                item["marker"] = f"{(tag << 10) | (item['positionMS'] // 100):016b}"
            with self.subTest(event=event, field=field, value=value):
                report = pilot.evaluate(REPORT, collect.encode(changed), collect.POLICY.read_bytes())
                scenario = pilot.scenarios(report)
                self.assertEqual(all(item["asPlanned"] for item in scenario.values()), planned)
                self.assertEqual(scenario["B1"]["outcome"], "violated")

    def test_command_control_removes_a_confirmed_engine_rejection(self):
        original = self.snapshot()
        witnesses = original["activations"][3]["run"]["observations"]
        witnesses[:] = [item for item in witnesses if item["kind"] not in ("first", "later")]
        witnesses[-1]["kind"] = "engineFailed"
        data = collect.encode(original)
        report = pilot.review(data, collect.digest(data), REPORT)
        self.assertEqual(report["scenarios"]["B1"]["firstGap"], "L7")
        self.assertEqual(report["derivedControls"]["commandOnly"]["levels"][7]["state"], "unknown")

    def test_live_partial_rollback_keeps_the_prior_measurements_and_external_pin(self):
        args = SimpleNamespace(source="a" * 40, work=self.evidence / "work",
                               scratch_path=self.evidence / "scratch", cache_path=self.evidence / "cache")

        invoked = {}
        def build(profile, cache, product, flags):
            if product == collect.REPORTER:
                return REPORT
            invoked[profile.name] = list(flags)
            return self.installed[profile.name]

        def partial(program, attempt):
            run = simulated(program, attempt)
            if self.installed["A"] == program and partial.activated:
                run["observations"] = run["observations"][:2]
            if self.installed["A"] == program:
                partial.activated = True
            return run

        partial.activated = False
        with patch.object(pilot, "build", side_effect=build), patch.object(pilot, "check_source"), \
                patch.object(collect, "launch", side_effect=partial):
            result = pilot.collect(args)
        self.assertEqual(result["provenance"]["configurations"], invoked)
        self.assertTrue(result["scenarios"]["A1"]["asPlanned"])
        self.assertTrue(result["scenarios"]["B1"]["asPlanned"])
        self.assertEqual(result["scenarios"]["A2"], dict(asPlanned=False, firstGap="L5", outcome="unknown"))
        self.assertEqual(result, pilot.replay(args.work / "evidence", result["digest"], REPORT))
        self.assertEqual(result["provenance"]["anchor"]["symbol"], "Player.resume(run:present:)")

    def test_wrong_installed_bytes_or_scope_during_launch(self):
        def substitute(path, attempt):
            value = simulated(path, attempt)
            if mode == "bytes":
                path.write_bytes(b"changed")
            else:
                value["scope"] = dict(value["scope"], enabled=False)
            return value

        for mode in ("bytes", "scope"):
            with self.subTest(mode=mode), patch.object(collect, "launch", side_effect=substitute):
                with self.assertRaisesRegex(ValueError, "installation or launch scope"):
                    collect.capture("2" * 40, self.installed, self.feature, self.passport, pilot.POLICY_PIN)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reporter", type=Path, required=True)
    REPORT = parser.parse_args().reporter.resolve(strict=True)
    unittest.main(argv=[__file__])
