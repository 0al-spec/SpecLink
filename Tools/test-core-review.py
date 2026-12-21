"""Exercise the Core MVP lookup on temporary copies, keeping every draft intact."""

import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
LOOKUP = Path("Tools/check-core-review.py")
DOCS = Path(".specgraph-workspace/docs")
RECORDS = DOCS / "reviews/0007-core-mvp"
NOTE = RECORDS / "review.md"
SELECTED = "SPECLINK-SPEC-0015#/acceptance/1"


class ReviewTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = TemporaryDirectory(prefix="speclink-core-review-")
        cls.addClassCleanup(temp.cleanup)
        cls.repo = Path(temp.name)
        subprocess.run(
            [
                "git",
                "clone",
                "-q",
                "--local",
                "--no-hardlinks",
                "--no-checkout",
                ROOT,
                cls.repo,
            ],
            check=True,
        )
        for path in [
            ROOT / LOOKUP,
            *(ROOT / RECORDS).glob("*.md"),
            *(ROOT / DOCS / "drafts").glob("*.yaml"),
        ]:
            target = cls.repo / path.relative_to(ROOT)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)

    def lookup(self, *args):
        return subprocess.run(
            [sys.executable, "-B", LOOKUP, self.specgraph, "--json", *args],
            cwd=self.repo,
            capture_output=True,
            text=True,
        )

    def read(self, *args):
        result = self.lookup(*args)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_inventory(self):
        result = self.read()
        self.assertIs(result["canonical"], False)
        self.assertEqual(result["admission"], "not_evaluated")
        self.assertEqual(result["inventory_counts"], {"exercised": 36, "partial": 2})
        self.assertEqual(len(result["criteria"]), 38)
        self.assertEqual(len(result["record_sha256"]), 7)
        for record, digest in result["record_sha256"].items():
            self.assertEqual(
                hashlib.sha256((self.repo / RECORDS / record).read_bytes()).hexdigest(),
                digest,
            )
        note = (self.repo / NOTE).read_text().splitlines()
        for key, row in result["criteria"].items():
            source = row["source"]
            data = (self.repo / source["path"]).read_bytes()
            self.assertEqual(source["sha256"], hashlib.sha256(data).hexdigest())
            self.assertEqual(source["revision"], result["revision"])
            self.assertEqual(source["pointer"], key.split("#")[1])
            self.assertTrue(note[row["line"] - 1].startswith(f"| [{key}]"))
        selected = self.read("--criterion", SELECTED)
        self.assertEqual(
            selected, {**result, "criteria": {SELECTED: result["criteria"][SELECTED]}}
        )

    def refused(self, *args):
        result = self.lookup(*args)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stdout, "")
        self.assertTrue(
            result.stderr.startswith("Core review unavailable:"), result.stderr
        )

    def test_wrong_selection(self):
        for key in ("", "SPECLINK-SPEC-0015#/acceptance/99"):
            with self.subTest(criterion=key):
                self.refused("--criterion", key)

    def test_entire_table_is_required_for_one_criterion(self):
        path = self.repo / NOTE
        text = path.read_text()
        self.addCleanup(path.write_text, text)
        first, second, *_ = (
            s for s in text.splitlines(True) if s.startswith("| [SPECLINK-SPEC")
        )
        for problem, modified in {
            "missing": text.replace(first, ""),
            "duplicate": text + second,
            "unknown": text.replace(first, first.replace("/0]", "/97]")),
            "reordered": text.replace(first + second, second + first),
            "wrong draft": text.replace(first, first.replace("0007.yaml", "0012.yaml")),
            "invented approval": text.replace(
                first, first.replace("exercised", "approved")
            ),
            "wrong revision": text.replace("Reviewed revision", "Old revision"),
        }.items():
            with self.subTest(problem=problem):
                self.assertNotEqual(text, modified)
                path.write_text(modified)
                self.refused("--criterion", SELECTED)

    def test_changed_and_missing_inputs(self):
        for relative in (
            DOCS / "drafts/SPECLINK-SPEC-0013.yaml",
            RECORDS / "core-2.md",
        ):
            with self.subTest(file=relative):
                path = self.repo / relative
                data = path.read_bytes()
                try:
                    path.write_bytes(data + b"\n")
                    self.refused("--criterion", SELECTED)
                    path.unlink()
                    self.refused("--criterion", SELECTED)
                finally:
                    path.write_bytes(data)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("specgraph", type=Path)
    ReviewTests.specgraph = parser.parse_args().specgraph.resolve(strict=True)
    unittest.main(argv=[sys.argv[0]])
