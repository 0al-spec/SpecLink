"""Synthetic replay and Swift catalog. These tests never launch the generator."""

import contextlib
import io
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import export
from history import digest, encode
from scenarios import INPUTS, REPO, explain, main, pilot, project
from test_export import fixture


def inputs():
    report, plan, passport, evidence, replay = fixture()
    pilot_path = INPUTS["planDigest"]
    plan["sources"][pilot_path] = pilot.digest(REPO / pilot_path)
    evidence["plan"] = digest(encode(plan))
    for event in report["history"]:
        event["plan"] = evidence["plan"]
    history = export.project(report, plan, passport, evidence, replay)
    catalog = pilot.read(REPO / INPUTS["mapDigest"])
    catalog.update(criterion=pilot.POSITION, criterionPointer="/acceptance/0",
                   namespace="ResumePosition", profile="resume", host="Player", member="resume",
                   binding="resume-position", probe="present",
                   nodePath=pilot.NODE, passportPath=INPUTS["passportDigest"], planPath=pilot_path)
    for key, path in INPUTS.items():
        catalog[key] = "sha256:" + pilot.digest(REPO / path)
    for scenario in catalog["scenarios"]:
        scenario.update(key="ResumePosition.scenarios." + scenario["id"].split("-")[-1].lower(),
                        title="private title", steps=["private step"])
    return history, catalog, plan


class ScenarioTests(unittest.TestCase):
    def test_observations_in_declaration_order_do_not_infer_a_verdict(self):
        history, catalog, plan = inputs()
        original = encode(history)
        data = project(history, encode(catalog), plan)
        self.assertEqual(encode(history), original)
        self.assertEqual(data["history_sha256"], digest(original))
        self.assertEqual(data["catalog_sha256"], digest(encode(catalog)))
        self.assertEqual(data["bdd_verdict"], "not_evaluated")
        self.assertEqual(data["admission"], "not_evaluated")
        self.assertEqual(data["trust"], "provider_reported")
        self.assertEqual(data["attempt_count"], 20)
        self.assertNotIn(b"private", encode(data))
        scenarios = {s["id"].split("-")[-1]: s for s in data["scenarios"]}
        self.assertEqual(len(scenarios), 12)
        self.assertEqual([key for key, row in scenarios.items() if not row["observations"]],
                         ["FOREIGN", "INVENTORY", "REPLAY"])
        self.assertEqual([a["scenario_id"] for a in data["unmapped"]], ["other-api"])
        self.assertEqual(data["unobserved_criteria"], [pilot.SILENT])
        regression = scenarios["REGRESSION"]
        self.assertEqual(regression["acceptance"], "/acceptance/1")
        self.assertEqual(data["criteria"][0], dict(id=pilot.POSITION, pointer="/acceptance/0"))
        self.assertEqual([a["scenario_id"] for a in regression["observations"]],
                         ["reference", "regression", "wrong-video"])
        self.assertEqual([a["sequence"] for a in regression["observations"]], [0, 2, 0])
        self.assertEqual([a["sequence"] for a in scenarios["ROLLBACK"]["observations"]], [0, 1, 2, 3])
        self.assertEqual(regression["observations"][0], scenarios["ROLLBACK"]["observations"][0])
        self.assertIn("new-session", scenarios["SCOPE"]["cases"])
        self.assertEqual(len({a["attempt"] for row in scenarios.values() for a in row["observations"]}), 19)

    def test_catalog_requires_exact_schema_policy_and_profile(self):
        for field, value in (("schemaVersion", True), ("schemaVersion", 1.0), ("schemaVersion", 2),
                             ("status", "approved"), ("gate", "required"), ("namespace", "Foreign"),
                             ("profile", "gate"), ("host", "OtherPlayer"), ("member", "play"),
                             ("binding", "gate-binding"), ("probe", "foreign")):
            history, catalog, plan = inputs()
            catalog[field] = value
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                project(history, encode(catalog), plan)

    def test_keys_must_address_the_declared_scenario_including_empty_rows(self):
        history, catalog, plan = inputs()
        rows = catalog["scenarios"]
        keys = [r["key"] for r in rows]
        for row, key in zip(rows, keys[1:] + keys[:1], strict=True):
            row["key"] = key
        with self.assertRaises(ValueError):
            project(history, encode(catalog), plan)
        history, catalog, plan = inputs()
        catalog["scenarios"][-1]["key"] = "foreign text"
        with self.assertRaises(ValueError):
            project(history, encode(catalog), plan)

    def test_reject_drift_in_source_pins_or_catalog(self):
        for field in (*INPUTS, "nodeID", "passportID", "nodePath", "planPath", "passportPath",
                      "criterion", "criterionPointer"):
            history, catalog, plan = inputs()
            catalog[field] = "foreign"
            with self.subTest(field=field), self.assertRaises(ValueError):
                project(history, encode(catalog), plan)
        history, catalog, plan = inputs()
        history["provenance"]["passport_sha256"] = "0" * 64
        with self.assertRaises(ValueError):
            project(history, encode(catalog), plan)
        history, catalog, plan = inputs()
        plan["sources"][INPUTS["planDigest"]] = "f" * 64
        with self.assertRaises(ValueError):
            project(history, encode(catalog), plan)
        history, catalog, plan = inputs()
        catalog["scenarios"][0]["cases"].append("cold")
        with self.assertRaises(ValueError):
            project(history, encode(catalog), plan)

    def test_a_current_catalog_cannot_relabel_a_pre_move_plan(self):
        history, catalog, plan = inputs()
        plan["node"] = pilot.ARCHIVED_NODE
        plan["sources"][pilot.ARCHIVED_NODE] = plan["sources"].pop(pilot.NODE)
        history["provenance"].update(plan_sha256=digest(encode(plan)), sources_sha256=digest(encode(plan["sources"])))
        with self.assertRaisesRegex(ValueError, "different measured source"):
            project(history, encode(catalog), plan)

    def test_reject_equal_condition_substitution_and_changed_activation(self):
        for change in ("case", "order", "build", "criterion", "silent"):
            history, catalog, plan = inputs()
            events = history["activations"]
            position, token = events[0]["obligations"]
            if change == "case":
                first = position["attempts"][0]
                control = next(a for a in position["attempts"] if a["scenario_id"] == "new-session")
                self.assertEqual(first["conditions_sha256"], control["conditions_sha256"])
                first["scenario_id"], control["scenario_id"] = control["scenario_id"], first["scenario_id"]
            if change == "order":
                events.reverse()
            if change == "build":
                events[0]["build"] = "B"
            if change == "criterion":
                position["criterion"] = pilot.SILENT
            if change == "silent":
                token["attempts"].append(position["attempts"][0])
            with self.subTest(change=change), self.assertRaises(ValueError):
                project(history, encode(catalog), plan)

    def test_generator_must_be_external_and_absolute_before_execution(self):
        with tempfile.TemporaryDirectory() as temporary, patch("scenarios.subprocess.run") as run:
            root = Path(temporary).resolve()
            archive = root / "archive"
            archive.mkdir()
            member = archive / "ScenarioGenerator"
            member.touch()
            alias = root / "alias"
            alias.symlink_to(member)
            hard = root / "other"
            hard.hardlink_to(member)
            for path in (member, alias, hard, Path("scenarios.py")):
                for option in ("generator", "spec_scenarios"):
                    with self.subTest(path=path, option=option), self.assertRaises((OSError, ValueError)):
                        explain(archive, **{option: path})
            run.assert_not_called()
            trusted = root / "tool"
            trusted.touch()
            explain(archive, trusted)
            self.assertEqual(run.call_args.args[0], [trusted, "--explain", *(REPO / p for p in INPUTS.values())])

    def test_public_cli_uses_the_repository_manifest_and_preserves_catalog_bytes(self):
        history, catalog, plan = inputs()
        raw = encode(catalog) + b"\n"
        with tempfile.TemporaryDirectory() as directory, patch("scenarios.subprocess.run") as run, \
                patch("scenarios.export.export", return_value=history):
            root = Path(directory).resolve()
            archive, tool = root / "archive", root / "spec-scenarios"
            archive.mkdir()
            tool.touch()
            (archive / "plan.json").write_bytes(encode(plan))
            (archive / "SpecScenarios.json").write_text("archive input")
            args = ["--archive", str(archive), "--revision", "a"*40, "--replay-sha256", "b"*64]
            run.return_value.stdout = raw
            expected = encode(project(history, raw, plan))
            for option in ("--spec-scenarios", "--generator"):
                output = root / option
                printed = io.StringIO()
                with self.subTest(option=option), patch("sys.argv", ["scenarios.py", *args, option, str(tool),
                                                                     "--output", str(output)]), \
                        contextlib.redirect_stdout(printed):
                    main()
                self.assertEqual(output.read_bytes(), expected)
                self.assertEqual(printed.getvalue().strip(), digest(expected))
                if option == "--spec-scenarios":
                    run.assert_called_once_with([tool, "--outcome-catalog", REPO / "Examples/PlayerResume/SpecScenarios.json"],
                                                cwd=REPO, check=True, stdout=subprocess.PIPE,
                                                stderr=subprocess.DEVNULL, timeout=30)

    def test_exclusive_catalog_modes_and_failed_tool_do_not_write(self):
        history, catalog, plan = inputs()
        with tempfile.TemporaryDirectory() as directory, patch("scenarios.subprocess.run") as run, \
                patch("scenarios.export.export", return_value=history) as replay:
            root = Path(directory).resolve()
            archive, tool, output = root / "archive", root / "spec-scenarios", root / "result.json"
            archive.mkdir()
            tool.touch()
            (archive / "plan.json").write_bytes(encode(plan))
            args = ["scenarios.py", "--archive", str(archive), "--revision", "a"*40,
                    "--replay-sha256", "b"*64, "--output", str(output)]

            def refuse(options):
                with patch("sys.argv", args + options), contextlib.redirect_stderr(io.StringIO()), \
                        self.assertRaises(SystemExit):
                    main()
                self.assertFalse(output.exists())

            public = ["--spec-scenarios", str(tool)]
            refuse([])
            refuse(public + ["--generator", str(tool)])
            replay.assert_not_called()
            refuse(["--spec-scenarios", "relative"])
            run.assert_not_called()
            run.side_effect = subprocess.CalledProcessError(1, [tool])
            refuse(public)
            run.side_effect = None
            run.return_value.stdout = encode(dict(catalog, planDigest="sha256:" + "f"*64))
            refuse(public)
            self.assertEqual(run.call_count, 2)
