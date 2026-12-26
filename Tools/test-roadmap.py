"""Exercise the draft projection with a trusted SpecGraph checkout."""

import json
import re
import runpy
import subprocess
import sys
import unittest
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory

import yaml

TOOL = Path(__file__).resolve().with_name("preview-roadmap.py")
PROJECT = runpy.run_path(str(TOOL))
WORKSPACE = PROJECT["WORKSPACE"]
CHECK = PROJECT["check_graph"]


class Roadmap(unittest.TestCase):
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

    def test_product_graph(self):
        drafts = {p.stem: p.read_bytes() for p in (WORKSPACE / "docs/drafts").glob("SPECLINK-SPEC-*.yaml")}
        with TemporaryDirectory() as temp:
            output = Path(temp) / "preview"
            command = [sys.executable, "-B", str(TOOL), str(SG), str(output)]
            summary = json.loads(subprocess.check_output(command))
            manifest = json.loads((output / "roadmap.json").read_bytes())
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
    unittest.main()
