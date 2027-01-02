"""Offline rejection checks for the player CI driver."""

from contextlib import redirect_stdout
from hashlib import sha256
import io
import json
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from xml.etree import ElementTree as ET


player = runpy.run_path(str(Path(__file__).with_name("check-player-example.py")))


class PlayerChecks(unittest.TestCase):
    def test_reviewed_player_bindings_use_only_the_archived_0052(self):
        root = player["ROOT"]
        example = player["PACKAGE"]
        manifest = (example / "SpecScenarios.json").read_bytes()
        config = json.loads(manifest)
        binding = json.loads((example / "scenarios.json").read_bytes())
        review = json.loads((root / "Experiments/GeneratedPlayerTests/review.json").read_bytes())
        fixture = "Experiments/PlayerResume/Fixtures/adopted-0052/SPECLINK-SPEC-0052.yaml"
        adopted = (root / fixture).read_bytes()
        pin = "sha256:" + sha256(adopted).hexdigest()
        self.assertEqual(config["node"]["path"], fixture)
        self.assertEqual(config["node"]["digest"], pin)
        self.assertEqual(binding["nodeDigest"], pin)
        self.assertEqual(review["revision"], pin)
        self.assertEqual(review["configurationSHA256"], sha256(manifest).hexdigest())
        self.assertEqual(review["counterexamples"]["knownZero"]["source"], fixture)

    def test_local_branch_and_mismatched_ontology_compilers_are_rejected(self):
        origin = "https://github.com/0al-spec/Ontology.git"
        revision = "f" * 40
        pin = dict(identity="ontology", kind="remoteSourceControl", location=origin, state=dict(revision=revision))
        dependency = dict(identity="ontology", type="sourceControl", url=origin, requirement=dict(revision=[revision]))
        player["check_compiler"](dict(dependencies=[dependency]), dict(pins=[pin]))
        for changed in (dict(type="fileSystem"), dict(url=origin + ".old"),
                        dict(requirement=dict(branch=["main"])), dict(requirement=dict(revision=["0" * 40]))):
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                player["check_compiler"](dict(dependencies=[dependency | changed]), dict(pins=[pin]))

    def test_failed_or_empty_generation_never_reuses_prior_ir(self):
        with tempfile.TemporaryDirectory() as directory:
            scratch = Path(directory)
            (scratch / "ontology.normalized.json").write_text("stale")
            for code in (0, 1):
                with self.subTest(code=code), patch("subprocess.run") as run, redirect_stdout(io.StringIO()) as out:
                    finding = dict(status="needs_rework", unresolved=2, diagnostic="recompile package.yaml")
                    run.side_effect = [subprocess.CompletedProcess([], code),
                                       subprocess.CompletedProcess([], 1, json.dumps(finding))]
                    with self.assertRaises(ValueError):
                        player["check_ontology"](["--force-resolved-versions"], scratch)
                    self.assertEqual(run.call_args.args[0][-2:], ["spec-ontology", "--generation-failed"])
                    self.assertEqual(json.loads(out.getvalue()), finding)

    def test_checker_requires_distinct_bindings_and_zero_exit(self):
        def compile_or_check(command, **options):
            self.assertEqual(options["cwd"], player["ROOT"])
            if "ontologyc" in command:
                self.assertIn(player["PACKAGE"] / "Ontology/package.yaml", command)
                (Path(command[-1]) / "ontology.normalized.json").write_text("fresh")
                return subprocess.CompletedProcess(command, 0)
            self.assertEqual(command[-1].read_text(), "fresh")
            return subprocess.CompletedProcess(command, exit_code, body)

        with tempfile.TemporaryDirectory() as work, patch("subprocess.run", side_effect=compile_or_check):
            row = dict(address="player/resume", state="matched")
            repeated = dict(status="matched", required=2, matched=2, invalid=0, gaps=0, unresolved=0,
                            bindings=[row, row])
            for exit_code, body in [(0, "{}"), (0, json.dumps(repeated)), (1, '{"status":"needs_rework"}')]:
                with self.subTest(exit_code=exit_code), redirect_stdout(io.StringIO()) as out:
                    with self.assertRaises(ValueError):
                        player["check_ontology"]([], Path(work))
                    if exit_code:
                        self.assertEqual(out.getvalue(), body)

    def test_binding_agreement_cannot_mask_a_swift_build_failure(self):
        matched = dict(status="matched", matched=2)
        with patch("subprocess.run", side_effect=subprocess.CalledProcessError(1, ["swift", "build"])):
            with self.assertRaises(ValueError), redirect_stdout(io.StringIO()) as out:
                player["build_current"](["swift", "build"], matched)
            finding = json.loads(out.getvalue())
            self.assertEqual(finding["status"], "needs_rework")
            self.assertEqual(finding["stage"], "Current")
            self.assertEqual(finding["ontology"], matched)
            self.assertIn("Swift", finding["diagnostic"])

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
        targets[1]["product_dependencies"] = ["GenerateSpecScenarios"]
        targets[0]["target_dependencies"] = ["PlaybackModel"]
        targets.append(dict(name="PlaybackModel", target_dependencies=["GeneratePlaybackOntology"]))
        targets.append(dict(name="GeneratePlaybackOntology", product_dependencies=["ontologyc"]))
        player["check_sources"](dict(targets=targets))
        targets[-1]["product_dependencies"] = []
        with self.assertRaisesRegex(ValueError, "ontologyc"):
            player["check_sources"](dict(targets=targets))

    def test_empty_incomplete_skipped_and_repeated_reports_are_refused(self):
        suite = ET.Element("testsuite")

        def reject(reason):
            with self.assertRaisesRegex(ValueError, reason):
                player["check_tests"](io.BytesIO(ET.tostring(suite)))

        reject("Missing")
        for group, methods in player["REQUIRED"].items():
            for method in methods:
                ET.SubElement(suite, "testcase", classname=f"PlayerResumeTests.{group}", name=method)
        # A report with every other test passing must still fail for each omitted check.
        for case in list(suite):
            with self.subTest(missing=case.get("name")):
                suite.remove(case)
                reject(case.get("name").split("(")[0])
                suite.append(case)
        case = suite[0]
        ET.SubElement(case, "skipped")
        reject("Unsuccessful")
        case.remove(case[0])
        suite.append(case)
        reject("Duplicate")


if __name__ == "__main__":
    unittest.main()
