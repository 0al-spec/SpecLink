"""Exercise SpecLink roadmap projections with a trusted SpecGraph checkout."""

import json
import re
import runpy
import subprocess
import sys
import unittest
from collections import Counter
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory

import yaml

TOOL = Path(__file__).resolve().with_name("preview-roadmap.py")
PROJECT = runpy.run_path(str(TOOL))
WORKSPACE = PROJECT["WORKSPACE"]
CHECK = PROJECT["check_graph"]


class Roadmap(unittest.TestCase):
    def test_split_obligations(self):
        from traceability.criterion_inputs import pinned_blob

        base = runpy.run_path(str(TOOL.with_name("check-core-review.py")))["BASE"]
        drafts = WORKSPACE / "docs/drafts"
        current = {
            p.stem.removeprefix("SPECLINK-SPEC-"): yaml.safe_load(p.read_bytes())
            for p in drafts.glob("SPECLINK-SPEC-*.yaml")
        }
        old = {}
        scenarios = []
        for key, retained in (("0001", 4), ("0003", 4), ("0005", 5)):
            path = (drafts / f"SPECLINK-SPEC-{key}.yaml").relative_to(PROJECT["REPO"])
            original = yaml.safe_load(pinned_blob(PROJECT["REPO"], base, path.as_posix()))
            old[key] = original["acceptance"]
            self.assertEqual(current[key]["acceptance"], old[key][:retained], key)
            native = original["specification"]["bdd_scenarios"]
            self.assertEqual(current[key]["specification"]["bdd_scenarios"], native, key)
            scenarios.extend(native)
        self.assertEqual(len(scenarios), 13)

        for key, parent in (("0041", "0001"), ("0042", "0005"), ("0043", "0036")):
            self.assertEqual(current[key]["refines"], [f"SPECLINK-SPEC-{parent}"], key)
        self.assertEqual(current["0041"]["acceptance"], old["0001"][4:6])
        self.assertEqual(current["0042"]["acceptance"], old["0003"][4:6] + [old["0005"][5]])
        self.assertEqual(current["0043"]["acceptance"][0], old["0005"][6])
        self.assertEqual(len(current["0043"]["acceptance"]), 2)

        occurrences = Counter(c for node in current.values() for c in node["acceptance"])
        originals = {c for criteria in old.values() for c in criteria}
        self.assertEqual(len(originals), 19)
        for criterion in originals:
            self.assertEqual(occurrences[criterion], 1, criterion)

    def test_m5_split_preserves_archived_claims_and_scenarios(self):
        parent, child = "SPECLINK-SPEC-0044", "SPECLINK-SPEC-0048"
        archive = WORKSPACE / f"docs/drafts/0008/{parent}.yaml"
        original = yaml.safe_load(archive.read_bytes())
        self.assertEqual(original["id"], parent)
        criteria = original["acceptance"]
        scenarios = original["specification"]["bdd_scenarios"]
        self.assertEqual(len(criteria), 7)
        self.assertEqual(len(scenarios), 9)

        root, nodes, _, _ = PROJECT["read_canonical"](WORKSPACE)
        CHECK(root, nodes)
        self.assertIn(child, nodes[parent]["depends_on"])
        self.assertEqual(nodes[child]["refines"], [parent])

        # Source positions are relative to the archived M5, not the renumbered nodes.
        for key, claims, examples in (
            (parent, (2, 3, 4, 6), (2, 3, 4, 8)),
            (child, (0, 1, 5), (0, 1, 5, 6, 7)),
        ):
            with self.subTest(node=key):
                node = nodes[key]
                self.assertEqual(node["acceptance"], [criteria[i] for i in claims])
                native = node["specification"]["bdd_scenarios"]
                self.assertEqual(native, [scenarios[i] for i in examples])
                evidence = node["acceptance_evidence"]
                self.assertEqual([entry["criterion"] for entry in evidence], node["acceptance"])
                for index, entry in enumerate(evidence):
                    pointer = f"{key}#/acceptance/{index}"
                    self.assertIsInstance(entry["evidence"], str, pointer)
                    self.assertTrue(entry["evidence"].strip(), pointer)

        pair = (nodes[parent], nodes[child])
        claims = Counter(c for node in pair for c in node["acceptance"])
        identities = Counter(
            case["id"] for node in pair for case in node["specification"]["bdd_scenarios"]
        )
        for criterion in criteria:
            self.assertEqual(claims[criterion], 1, criterion)
        for scenario in scenarios:
            self.assertEqual(identities[scenario["id"]], 1, scenario["id"])

    def test_m9_adoption_preserves_criterion_addresses_and_scenarios(self):
        key = "SPECLINK-SPEC-0049"
        archive = WORKSPACE / f"docs/drafts/0009/{key}.yaml"
        draft = yaml.safe_load(archive.read_bytes())
        _, nodes, _, _ = PROJECT["read_canonical"](WORKSPACE)
        self.assertEqual(draft["id"], key)
        self.assertIn(key, nodes)
        node = nodes[key]
        self.assertEqual(node["refines"], ["SPECLINK-SPEC-0005"])
        self.assertEqual(len(draft["acceptance"]), 5)
        self.assertEqual(node["acceptance"], draft["acceptance"])
        scenarios = draft["specification"]["bdd_scenarios"]
        self.assertEqual(len(scenarios), 11)
        self.assertEqual(node["specification"]["bdd_scenarios"], scenarios)

        evidence = node["acceptance_evidence"]
        self.assertEqual([entry["criterion"] for entry in evidence], node["acceptance"])
        for index, entry in enumerate(evidence):
            pointer = f"{key}#/acceptance/{index}"
            with self.subTest(pointer=pointer):
                self.assertEqual(set(entry), {"criterion", "evidence"})
                source = entry["evidence"]
                self.assertTrue(source.startswith(pointer + " "), source)
                self.assertEqual(len(re.findall(r"SPECLINK-SPEC-\d+#/acceptance/\d+", source)), 1)
                self.assertRegex(source, r"https://github\.com/0al-spec/SpecLink/blob/[0-9a-f]{40}/\S+")
                self.assertRegex(source, r"\bprovider_reported\b")
                self.assertRegex(source, r"\bnot_evaluated\b")

    def test_m10_adoption_preserves_criterion_addresses_and_scenarios(self):
        key = "SPECLINK-SPEC-0050"
        archive = WORKSPACE / f"docs/drafts/0010/{key}.yaml"
        draft = yaml.safe_load(archive.read_bytes())
        _, nodes, _, _ = PROJECT["read_canonical"](WORKSPACE)
        self.assertEqual(draft["id"], key)
        self.assertIn(key, nodes)
        node = nodes[key]
        self.assertEqual(node["refines"], ["SPECLINK-SPEC-0013"])
        self.assertEqual(len(draft["acceptance"]), 5)
        self.assertEqual(node["acceptance"], draft["acceptance"])
        scenarios = draft["specification"]["bdd_scenarios"]
        self.assertEqual(len(scenarios), 15)
        self.assertEqual(node["specification"]["bdd_scenarios"], scenarios)

    def test_specification_trace_adoption_preserves_criterion_addresses_and_scenarios(self):
        key = "SPECLINK-SPEC-0051"
        archive = WORKSPACE / f"docs/drafts/0011/{key}.yaml"
        draft = yaml.safe_load(archive.read_bytes())
        _, nodes, _, _ = PROJECT["read_canonical"](WORKSPACE)
        self.assertEqual(draft["id"], key)
        self.assertEqual(draft["draft_status"], "pre_canonical")
        self.assertIn(key, nodes)
        node = nodes[key]
        self.assertNotIn("draft_status", node)
        self.assertEqual(node["refines"], ["SPECLINK-SPEC-0039"])
        self.assertEqual(node["refines"], draft["refines"])
        self.assertEqual(node["depends_on"], draft["depends_on"])
        self.assertCountEqual(node["relates_to"], draft["relates_to"])
        self.assertEqual(len(draft["acceptance"]), 5)
        self.assertEqual(node["acceptance"], draft["acceptance"])
        for field in ("objective", "scope"):
            self.assertEqual(node["specification"][field], draft["specification"][field], field)
        scenarios = draft["specification"]["bdd_scenarios"]
        self.assertEqual(len(scenarios), 15)
        self.assertEqual(node["specification"]["bdd_scenarios"], scenarios)

    def test_player_resume_adoption_preserves_criterion_addresses_and_scenarios(self):
        key = "SPECLINK-SPEC-0052"
        archive = WORKSPACE / f"docs/drafts/0012/{key}.yaml"
        draft = yaml.safe_load(archive.read_bytes())
        adopted = PROJECT["REPO"] / "Experiments/PlayerResume/Fixtures/adopted-0052/SPECLINK-SPEC-0052.yaml"
        raw = adopted.read_bytes()
        self.assertEqual(sha256(raw).hexdigest(), "2368547b39286ebc76192e7eb1b3f82c74358ac145f50e72316cf6b8918033bb")
        node = yaml.safe_load(raw)
        self.assertEqual(draft["id"], key)
        self.assertEqual(draft["draft_status"], "pre_canonical")
        self.assertEqual(node["id"], key)
        self.assertNotIn("draft_status", node)
        self.assertEqual(node["refines"], ["SPECLINK-SPEC-0030"])
        self.assertEqual(node["refines"], draft["refines"])
        self.assertEqual(node["depends_on"], draft["depends_on"])
        self.assertCountEqual(node["relates_to"], draft["relates_to"])
        self.assertEqual(len(draft["acceptance"]), 5)
        self.assertEqual(node["acceptance"], draft["acceptance"])
        for field in ("objective", "scope"):
            self.assertEqual(node["specification"][field], draft["specification"][field], field)
        scenarios = draft["specification"]["bdd_scenarios"]
        self.assertEqual(len(scenarios), 12)
        self.assertEqual(node["specification"]["bdd_scenarios"], scenarios)

    def test_client_boundary_does_not_publish_the_historical_player_claims(self):
        key = "SPECLINK-SPEC-0052"
        _, nodes, sources, _ = PROJECT["read_canonical"](WORKSPACE)
        node = nodes[key]
        self.assertEqual(sources[key]["path"], f"specs/nodes/{key}.yaml")
        self.assertNotEqual(sources[key]["sha256"], "2368547b39286ebc76192e7eb1b3f82c74358ac145f50e72316cf6b8918033bb")
        self.assertEqual(node["refines"], ["SPECLINK-SPEC-0030"])
        self.assertIn("docs/0052-client-boundary.md", node["inputs"])
        self.assertNotIn("docs/proposals/0012-player-resume.md", node["inputs"])
        scenarios = node["specification"]["bdd_scenarios"]
        self.assertTrue(scenarios)
        for scenario in scenarios:
            self.assertTrue(scenario["id"].startswith("SPECLINK-CLIENT-0052-"), scenario["id"])
        self.assertNotIn("player.resume.", json.dumps([node["acceptance"], scenarios]).lower())

    def test_invalid_topology(self):
        for relation, target in (("relates_to", "missing"), ("depends_on", "a"), ("refines", "missing")):
            with self.subTest(relation=relation):
                child = {"refines": ["root"], relation: [target]}
                with self.assertRaises(ValueError):
                    CHECK("root", {"root": {}, "a": child})
        with self.assertRaises(ValueError):
            CHECK("root", {"root": {}, "other": {}})

    def test_cycles(self):
        for relation in ("depends_on", "refines"):
            pair = {"a": {"refines": ["root"]}, "b": {"refines": ["root"]}}
            pair["a"][relation] = ["b"]
            pair["b"][relation] = ["a"]
            with self.assertRaises(ValueError):
                CHECK("root", {"root": {}, **pair})

    def test_canonical_sources_required(self):
        with TemporaryDirectory() as temp:
            workspace = Path(temp)
            with self.assertRaisesRegex(ValueError, "canonical roadmap root"):
                PROJECT["read_canonical"](workspace)
            directory = workspace / "specs/nodes"
            directory.mkdir(parents=True)
            (directory / "SPECLINK-SPEC-0016.yaml").write_text(
                "id: SPECLINK-SPEC-0016\nkind: spec\ndraft_status: pre_canonical\n"
            )
            with self.assertRaisesRegex(ValueError, "canonical SpecLink node"):
                PROJECT["read_canonical"](workspace)

    def test_canonical_graph(self):
        nodes = {p.stem: p.read_bytes() for p in (WORKSPACE / "specs/nodes").glob("*.yaml")}
        with TemporaryDirectory() as temp:
            output = Path(temp) / "preview"
            command = [sys.executable, "-B", str(TOOL), str(SG), str(output)]
            summary = json.loads(subprocess.check_output(command))
            manifest = json.loads((output / "roadmap.json").read_bytes())
            self.assertTrue(summary["canonical"])
            self.assertEqual(summary["admission"], "not_evaluated")
            self.assertNotIn("core_review", summary)
            self.assertNotIn("review", manifest)
            self.assertNotIn("adoption_0017_sources", manifest)
            self.assertEqual(set(manifest["sources"]), set(nodes))
            self.assertEqual(summary["nodes"], len(nodes))
            criteria = scenarios = 0
            for key, raw in nodes.items():
                path = output / "specs/nodes" / f"{key}.yaml"
                self.assertEqual(path.read_bytes(), raw, key)
                source = manifest["sources"][key]
                self.assertEqual(source["path"], path.relative_to(output).as_posix())
                self.assertEqual(source["sha256"], sha256(raw).hexdigest())
                self.assertEqual(source["preview_sha256"], source["sha256"])
                data = json.loads(path.with_suffix(".scenarios.json").read_bytes())
                self.assertEqual(data["node_sha256"], source["sha256"])
                self.assertEqual(data["node_id"], key)
                node = yaml.safe_load(raw)
                self.assertIsInstance(node.get("prompt"), str, key)
                self.assertTrue(node["prompt"].strip(), key)
                for field in ("outputs", "allowed_paths"):
                    self.assertIsInstance(node.get(field), list, f"{key} {field}")
                    self.assertIn(source["path"], node[field], f"{key} {field}")
                native = node["specification"]["bdd_scenarios"]
                self.assertEqual(data["scenario_projection"]["native"], native)
                criteria += len(node["acceptance"])
                scenarios += len(native)
            self.assertEqual(summary["criteria"], criteria)
            self.assertEqual(summary["scenarios"], scenarios)

    def test_m11_m16_graph(self):
        canonical = {p.stem: p for p in (WORKSPACE / "specs/nodes").glob("*.yaml")}
        drafts = {p.stem: p for p in (WORKSPACE / "docs/drafts/0017").glob("*.yaml")}
        self.assertEqual(set(drafts), {f"SPECLINK-SPEC-{n:04d}" for n in range(57, 63)})
        self.assertLessEqual(drafts.keys(), canonical.keys())
        with TemporaryDirectory() as temp:
            output = Path(temp) / "preview"
            command = [sys.executable, "-B", str(TOOL), "--m11-m16", str(SG), str(output)]
            summary = json.loads(subprocess.check_output(command))
            manifest = json.loads((output / "roadmap.json").read_bytes())
            self.assertTrue(manifest["canonical"])
            self.assertEqual(manifest["admission"], "not_evaluated")
            self.assertNotIn("review", manifest)
            self.assertEqual(summary["nodes"], len(canonical))
            self.assertEqual(set(manifest["sources"]), set(canonical))
            self.assertEqual(set(manifest["adoption_0017_sources"]), set(drafts))
            for key, source in canonical.items():
                path = output / "specs/nodes" / source.name
                entry = manifest["sources"][key]
                self.assertEqual(path.read_bytes(), source.read_bytes(), key)
                self.assertEqual(entry["path"], source.relative_to(WORKSPACE).as_posix())
                self.assertEqual(entry["sha256"], sha256(source.read_bytes()).hexdigest())
                self.assertEqual(entry["preview_sha256"], entry["sha256"])
            for key, draft in drafts.items():
                archive = manifest["adoption_0017_sources"][key]
                self.assertEqual(archive["path"], draft.relative_to(WORKSPACE).as_posix())
                self.assertEqual(archive["sha256"], sha256(draft.read_bytes()).hexdigest())
                original = yaml.safe_load(draft.read_bytes())
                path = output / "specs/nodes" / draft.name
                projected = yaml.safe_load(path.read_bytes())
                self.assertNotIn("draft_status", projected)
                self.assertNotIn(" · Draft · ", projected["title"])
                self.assertEqual(projected["title"], original["title"])
                sidecar = json.loads(path.with_suffix(".scenarios.json").read_bytes())
                self.assertEqual(sidecar["node_sha256"], manifest["sources"][key]["sha256"])
                self.assertEqual(
                    sidecar["scenario_projection"]["native"], original["specification"]["bdd_scenarios"]
                )

    def test_m11_m16_preserves_semantics_across_lifecycle_changes(self):
        _, nodes, _, _ = PROJECT["read_canonical"](WORKSPACE)
        key = "SPECLINK-SPEC-0057"
        check = PROJECT["check_milestones"]
        adopted = nodes.pop(key)
        with self.assertRaisesRegex(ValueError, "0057"):
            check(WORKSPACE, nodes)
        nodes[key] = {**adopted, "status": "reviewed"}
        check(WORKSPACE, nodes)
        for field in ("title", "inputs", "refines", "depends_on", "relates_to", "acceptance"):
            nodes[key] = {**adopted, field: "changed" if field == "title" else ["changed"]}
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, field):
                check(WORKSPACE, nodes)
        nodes[key] = adopted
        spec = adopted["specification"]
        scenarios = spec["bdd_scenarios"]
        for ordered in (spec["scope"]["in"], scenarios, scenarios[0]["steps"]):
            ordered.reverse()
            with self.assertRaisesRegex(ValueError, "specification"):
                check(WORKSPACE, nodes)
            ordered.reverse()

    def test_m11_m16_conflicts(self):
        with TemporaryDirectory() as temp:
            link = Path(temp) / "checkout"
            link.symlink_to(PROJECT["REPO"], target_is_directory=True)
            command = [sys.executable, "-B", str(TOOL), "--m11-m16", str(SG)]
            for flags, target in ((["--draft"], Path(temp) / "preview"), ([], link / Path(temp).name)):
                result = subprocess.run([*command, *flags, str(target)], capture_output=True)
                self.assertEqual(result.returncode, 2)
                self.assertFalse(target.exists())

    def test_m11_m16_rejects_changes_to_archived_draft_authority(self):
        _, nodes, _, _ = PROJECT["read_canonical"](WORKSPACE)
        with TemporaryDirectory() as temp:
            workspace = Path(temp).resolve()
            directory = workspace / "docs/drafts/0017"
            directory.mkdir(parents=True)
            for number in range(57, 63):
                (directory / f"SPECLINK-SPEC-{number:04d}.yaml").touch()
            path = directory / "SPECLINK-SPEC-0057.yaml"
            source = yaml.safe_load((WORKSPACE / path.relative_to(workspace)).read_bytes())
            for field, value in (
                ("status", "reviewed"),
                ("draft_status", "adopted"),
                ("admission", "accepted"),
                ("acceptance_evidence", ["unreviewed"]),
            ):
                with self.subTest(field=field), self.assertRaisesRegex(ValueError, "0057"):
                    path.write_text(yaml.safe_dump({**source, field: value}))
                    PROJECT["check_milestones"](workspace, nodes)

    def test_draft_graph(self):
        drafts = {p.stem: p.read_bytes() for p in (WORKSPACE / "docs/drafts").glob("SPECLINK-SPEC-*.yaml")}
        with TemporaryDirectory() as temp:
            output = Path(temp) / "preview"
            command = [sys.executable, "-B", str(TOOL), "--draft", str(SG), str(output)]
            summary = json.loads(subprocess.check_output(command))
            manifest = json.loads((output / "roadmap.json").read_bytes())
            environment = json.loads((output / "runs/project_environment.json").read_bytes())
            limit = environment["structural_limits"]["effective_thresholds"]["atomicity_max_acceptance"]
            self.assertFalse(manifest["canonical"])
            self.assertEqual(manifest["admission"], "not_evaluated")
            self.assertEqual(summary["root"], "SPECLINK-SPEC-0016")
            self.assertEqual(set(manifest["sources"]), set(drafts))
            self.assertEqual(summary["core_review"], {"exercised": 36, "partial": 2})
            self.assertNotEqual(subprocess.run(command, capture_output=True).returncode, 0)
            scenarios, findings = [], []
            for key, raw in drafts.items():
                path = output / "specs/nodes" / f"{key}.yaml"
                candidate = yaml.safe_load(raw)
                projected = yaml.safe_load(path.read_bytes())
                entry = manifest["sources"][key]
                self.assertEqual((WORKSPACE / entry["path"]).read_bytes(), raw)
                self.assertEqual(entry["sha256"], sha256(raw).hexdigest())
                self.assertEqual(projected["acceptance"], candidate["acceptance"])
                self.assertLessEqual(len(projected["acceptance"]), limit, key)
                self.assertEqual(projected["draft_status"], "pre_canonical")
                self.assertNotIn("acceptance_evidence", projected)
                data = json.loads(path.with_suffix(".scenarios.json").read_bytes())
                self.assertEqual(data["node_sha256"], sha256(path.read_bytes()).hexdigest())
                self.assertEqual(data["node_id"], key)
                native = data["scenario_projection"]["native"]
                self.assertEqual(native, candidate["specification"]["bdd_scenarios"])
                scenarios.extend(item["id"] for item in native)
                findings.extend(re.findall(r"^EO-(\d+)", "\n".join(candidate["acceptance"]), re.M))
            self.assertEqual(len(set(scenarios)), summary["scenarios"])
            self.assertCountEqual(findings, [f"{i:02}" for i in range(1, 15)])
            for key, pointer in (("0008", 1), ("0015", 3)):
                path = output / f"specs/nodes/SPECLINK-SPEC-{key}.yaml"
                self.assertIn(f"/acceptance/{pointer} partial", path.read_text())


if __name__ == "__main__":
    SG = Path(sys.argv.pop(1)).resolve(strict=True)
    sys.path.insert(0, str(SG / "tools"))
    unittest.main()
