"""Portable checks use synthetic records, temporary Git objects and the checked-in passport."""

from copy import deepcopy
from pathlib import Path
import stat
import subprocess
import tempfile
import unittest
from uuid import UUID

from export import FOCUS, PLAYER, check_directory, measured, pilot, project, write
from history import digest, document, encode
from collect import prepare
from sources import verify


def fixture():
    def key():
        nonlocal counter
        counter += 1
        return str(UUID(int=counter))

    counter = 0
    passport = pilot.read(pilot.HERE / "passport.json")
    plan = dict(node=pilot.NODE, sources={pilot.NODE: pilot.REVISION, PLAYER + "passport.json": pilot.PASSPORT_SHA256},
                inventory={pilot.POSITION: "/acceptance/0", pilot.SILENT: "/acceptance/3"},
                policy=pilot.POLICY, history=[])
    report = dict(format=2, candidate=pilot.NODE, authority="provider_reported", admission="not_evaluated", dirty=False,
                  passport=pilot.PASSPORT_SHA256, revision=pilot.REVISION, commit="b"*40, run=key(),
                  comparison={"evidence": "c"*64}, policy=pilot.POLICY, builds={}, history=[])
    evidence = dict(plan="a"*64, attempts=[])
    for index, (name, build, enabled, cases) in enumerate(pilot.matrix()):
        artifact = digest(build.encode())
        report["builds"][build] = dict(artifact=artifact, testBundle="d"*64, flags=pilot.FLAGS[build])
        activation = key()
        plan["history"].append(dict(id=activation, name=name, cases=cases))
        attempts = []
        for case in cases:
            case.update(attempt=key(), expected=pilot.expected(case))
            status = "met" if enabled else "unavailable"
            row = dict(attempt=case["attempt"], operation=key(), outcome=status)
            evidence["attempts"].append(dict(row, activation=activation, artifact=artifact, journal=digest(encode(row))))
            value = case["expected"]["ms"] if enabled else None
            attempts.append(dict(row, name=case["name"], expected=case["expected"], decisionMS=value,
                                 playMS=value, effect=value, executed=enabled,
                                 decisionCorrect=True if enabled else None, transferEqual=True if enabled else None,
                                 gap=None if enabled else "disabled", last="first_frame" if enabled else "configured"))
        report["history"].append(dict(sequence=index, id=activation, name=name, enabled=enabled,
                                      plan=evidence["plan"], build=build, artifact=artifact,
                                      obligations={pilot.POSITION: dict(tests=pilot.TESTS, attempts=attempts),
                                                   pilot.SILENT: dict(tests=[], attempts=[], outcome="unobserved")}))
    return report, plan, passport, evidence, "e"*64


class ProjectionTests(unittest.TestCase):
    def document_input(self):
        ids = ["focus", "silent", "additional"]
        passport = dict(metadata=dict(feature_id="feature", passport_id="passport"),
                        spec=dict(intent=dict(acceptance_criteria=[dict(id=k) for k in ids])))
        pointers = {k: f"/acceptance/{i}" for i, k in enumerate(ids)}
        builds = [dict(id=k, artifact_sha256=digest(k.encode())) for k in ("A", "B")]
        focus = dict(criterion="focus", conditions_sha256=digest(b"conditions"))
        history = []
        for i, build in enumerate(builds):
            facts = {k: dict(tests=0, attempts=[]) for k in ids}
            selected = dict(selected=True, scenario_id="target", conditions_sha256=focus["conditions_sha256"])
            facts["focus"] = dict(tests=1, attempts=[selected])
            history.append(dict(build=build["id"], artifact_sha256=build["artifact_sha256"],
                                sequence=i, id=str(i), selected_scenario_id="target", obligations=facts))

        return dict(passport=passport, pointers=pointers, node="node", builds=builds,
                    history=history, focus=focus, provenance={})

    def test_document_requires_explicit_facts_for_every_criterion_per_activation(self):
        data = self.document_input()
        facts = data["history"][-1]["obligations"]
        empty = facts.pop("additional")
        with self.assertRaises(ValueError):
            document(**data)
        facts["additional"] = empty
        self.assertEqual(document(**data)["activations"][-1]["obligations"][-1],
                         dict(criterion="additional", tests=0, attempts=[]))
        facts["unknown"] = empty
        with self.assertRaises(ValueError):
            document(**data)

    def test_scenario_names_are_bounded_and_unique_per_activation_and_criterion(self):
        data = self.document_input()
        facts = data["history"][-1]["obligations"]
        controls = facts["focus"]["attempts"]
        controls.append(dict(selected=False, scenario_id="a_0-" * 16))
        facts["additional"]["attempts"].append(dict(selected=False, scenario_id="target"))
        document(**data)
        for invalid in ("", "target", "A", "2nd", "_name", "name\n", "a" * 65, "a.b", 3, None):
            controls[-1]["scenario_id"] = invalid
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                document(**data)

    def test_selection_must_match_independent_scenario_pin(self):
        data = self.document_input()
        event = data["history"][0]
        selected, = event["obligations"]["focus"]["attempts"]
        control = dict(selected, selected=False, scenario_id="new-session")
        event["obligations"]["focus"]["attempts"].append(control)
        for pin, first, second in (("target", False, True), ("target", False, False),
                                   ("target", True, True), ("", True, False), ("new-session", True, False)):
            event["selected_scenario_id"] = pin
            selected["selected"], control["selected"] = first, second
            with self.subTest(pin=pin, first=first, second=second), self.assertRaises(ValueError):
                document(**data)

    def test_player_report_requires_exact_obligations_on_reactivation(self):
        for criterion in (pilot.POSITION, pilot.SILENT, "unknown"):
            data = fixture()
            obligations = data[0]["history"][-1]["obligations"]
            if criterion == "unknown":
                obligations[criterion] = dict(tests=[], attempts=[], outcome="unobserved")
            else:
                del obligations[criterion]
            with self.subTest(criterion=criterion), self.assertRaises(ValueError):
                project(*data)

    def test_inventory_includes_silent_criterion_and_reactivation(self):
        data = fixture()
        doc = project(*data)
        self.assertEqual(doc["schema"], "speclink.outcome_history.v2")
        self.assertEqual(doc["admission"], "not_evaluated")
        self.assertEqual(doc["trust"], "provider_reported")
        activations = doc["activations"]
        self.assertEqual([a["build"] for a in activations], ["A", "B", "B", "A"])
        self.assertEqual([a["enabled"] for a in activations], [True, False, True, True])
        self.assertNotEqual(activations[0]["id"], activations[-1]["id"])
        self.assertEqual([len(a["obligations"][0]["attempts"]) for a in activations], [16, 1, 2, 1])
        for event, (name, _, _, cases) in zip(activations, pilot.matrix(), strict=True):
            measured_row, silent = event["obligations"]
            self.assertEqual(silent, dict(criterion=pilot.SILENT, tests=0, attempts=[]))
            self.assertEqual(sum(a["selected"] for a in measured_row["attempts"]), 1)
            self.assertEqual(event["selected_scenario_id"], FOCUS[name])
            self.assertEqual([a["scenario_id"] for a in measured_row["attempts"]], [c["name"] for c in cases])
            self.assertEqual([a["scenario_id"] for a in measured_row["attempts"] if a["selected"]], [FOCUS[name]])
        initial = {a["scenario_id"]: a for a in activations[0]["obligations"][0]["attempts"]}
        self.assertEqual(initial["reference"]["conditions_sha256"], initial["new-session"]["conditions_sha256"])
        self.assertFalse(initial["new-session"]["selected"])
        raw = encode(doc)
        for redacted in (data[0]["run"], data[3]["attempts"][0]["operation"], "clip-a", "testDelivery"):
            self.assertNotIn(redacted.encode(), raw)

    def test_reject_scenario_substitution_even_with_identical_conditions(self):
        for source in ("replay", "plan", "both", "journal", "activation"):
            report, plan, passport, evidence, replay = fixture()
            rows = report["history"][0]["obligations"][pilot.POSITION]["attempts"]
            cases = plan["history"][0]["cases"]
            control = next(i for i, case in enumerate(cases) if case["name"] == "new-session")
            if source in ("replay", "both"):
                rows[0]["name"], rows[control]["name"] = rows[control]["name"], rows[0]["name"]
            if source in ("plan", "both"):
                cases[0]["name"], cases[control]["name"] = cases[control]["name"], cases[0]["name"]
            if source == "journal":
                records = evidence["attempts"]
                records[0], records[control] = records[control], records[0]
            if source == "activation":
                report["history"][0]["name"] = plan["history"][0]["name"] = "rollback"
            with self.subTest(source=source), self.assertRaises(ValueError):
                project(report, plan, passport, evidence, replay)

    def test_reject_drift_or_ambiguity(self):
        data = fixture()
        for change in (
            lambda r, p, fp, e: r.update(dirty=True),
            lambda r, p, fp, e: r.update(admission="passed"),
            lambda r, p, fp, e: p["inventory"].pop(pilot.SILENT),
            lambda r, p, fp, e: r["history"][0]["obligations"][pilot.SILENT].update(tests=["foreign"]),
            lambda r, p, fp, e: p["inventory"].update({pilot.SILENT: "/acceptance/0"}),
            lambda r, p, fp, e: fp["spec"]["intent"]["acceptance_criteria"].append({"id": "new"}),
            lambda r, p, fp, e: e["attempts"][0].update(operation="foreign"),
            lambda r, p, fp, e: e["attempts"][0].update(artifact="f"*64),
            lambda r, p, fp, e: p["history"][2]["cases"][0].update(apiMS=0),
            lambda r, p, fp, e: p["history"][2]["cases"][1].update(name=FOCUS["enabled"]),
            lambda r, p, fp, e: r["history"][-1].update(sequence=0),
            lambda r, p, fp, e: p["sources"].update({pilot.NODE: "0"*64}),
        ):
            changed = deepcopy(data)
            change(*changed[:4])
            with self.subTest(change=change), self.assertRaises(ValueError):
                project(*changed)

    def test_new_plans_measure_only_the_fixture_and_archives_keep_their_exact_address(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            plan, _, _ = prepare(root)
            self.assertEqual(plan["node"], pilot.NODE)
            self.assertEqual(digest((root / "candidate.yaml").read_bytes()), pilot.REVISION)
            self.assertEqual(plan["sources"][pilot.NODE], pilot.REVISION)
            self.assertNotIn(pilot.ARCHIVED_NODE, plan["sources"])
            self.assertTrue(measured(pilot.NODE))
            self.assertFalse(measured(pilot.ARCHIVED_NODE))

            plan["node"] = pilot.ARCHIVED_NODE
            plan["sources"][pilot.ARCHIVED_NODE] = plan["sources"].pop(pilot.NODE)
            (root / "plan.json").write_bytes(encode(plan))
            self.assertEqual(pilot.check_plan(root)[0]["node"], pilot.ARCHIVED_NODE)
            self.assertTrue(measured(pilot.ARCHIVED_NODE, node=plan["node"]))
            self.assertFalse(measured(pilot.NODE, node=plan["node"]))

            plan["sources"][pilot.NODE] = pilot.REVISION
            (root / "plan.json").write_bytes(encode(plan))
            with self.assertRaisesRegex(ValueError, "candidate source mismatch"):
                pilot.check_plan(root)
            del plan["sources"][pilot.NODE]
            (root / "candidate.yaml").write_bytes(b"foreign")
            plan["sources"][pilot.ARCHIVED_NODE] = plan["candidate"] = digest(b"foreign")
            (root / "plan.json").write_bytes(encode(plan))
            with self.assertRaisesRegex(ValueError, "candidate revision"):
                pilot.check_plan(root)

    def test_source_inventory_uses_historical_blobs(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work).resolve()

            def git(*args):
                return subprocess.check_output(["git", "-C", work, *args]).decode().strip()

            git("init", "-q")
            src = root / "Sources/Rule.swift"
            src.parent.mkdir()
            src.write_bytes(b"rule")
            git("add", ".")
            git("-c", "user.name=Example", "-c", "user.email=test@example.org",
                "-c", "commit.gpgsign=false", "commit", "-qm", "fixture")
            commit = git("rev-parse", "HEAD")
            src.write_bytes(b"changed")
            verify(root, commit, {"Sources/Rule.swift": digest(b"rule")}, measured)
            for pins in ({}, {"Sources/Rule.swift": digest(b"changed")}):
                with self.assertRaises(ValueError):
                    verify(root, commit, pins, measured)
            with self.assertRaises(ValueError):
                verify(root, "main", {}, measured)

    def test_archive_and_private_output(self):
        with tempfile.TemporaryDirectory() as work:
            parent = Path(work).resolve()
            root = parent / "archive"
            root.mkdir()
            path = parent / "receipt.json"
            write(root, path, b"{}")
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
            with self.assertRaises(FileExistsError):
                write(root, path, b"{}")
            with self.assertRaises(ValueError):
                write(root, root / "receipt.json", b"{}")
            (root / "link").symlink_to(path)
            with self.assertRaises(ValueError):
                check_directory(root)
