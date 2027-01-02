"""Exercise Swift test product selection without a Swift compiler."""

from pathlib import Path
import runpy
from tempfile import TemporaryDirectory
import unittest

proof = runpy.run_path(str(Path(__file__).with_name("check-parcel-proof.py")))


class ProductTests(unittest.TestCase):
    def setUp(self):
        work = TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)
        self.runner = self.root / "ParcelChecks-test-runner"
        self.library = self.root / "ParcelChecks.so"
        self.legacy = self.root / "ParcelProofPackageTests.xctest"

    def product(self):
        return proof["test_product"](self.root)

    def test_split_runner_and_library_are_both_hashed(self):
        self.runner.write_bytes(b"runner")
        self.library.write_bytes(b"tests")
        initial = self.product()
        self.assertEqual(initial, dict(artifact=proof["digest"](self.library), runner=proof["digest"](self.runner)))
        self.library.write_bytes(b"remote tests")
        self.assertNotEqual(initial["artifact"], self.product()["artifact"])
        self.runner.write_bytes(b"other runner")
        self.assertNotEqual(initial["runner"], self.product()["runner"])

    def test_legacy_and_darwin_products(self):
        self.legacy.write_bytes(b"tests")
        expected = dict(artifact=proof["digest"](self.legacy))
        self.assertEqual(self.product(), expected)
        self.legacy.unlink()
        mac = self.root / "ParcelChecks.xctest/Contents/MacOS"
        mac.mkdir(parents=True)
        with self.assertRaises(ValueError):
            self.product()
        (mac / "ParcelChecks").write_bytes(b"tests")
        self.assertEqual(self.product(), expected)

    def test_missing_mixed_and_foreign_products(self):
        for path in (self.runner, self.library, self.root / "AnotherPackageTests.xctest"):
            with self.subTest(name=path.name):
                path.write_bytes(b"orphan")
                with self.assertRaises(ValueError):
                    self.product()
                self.legacy.write_bytes(b"stale")
                with self.assertRaises(ValueError):
                    self.product()
                self.legacy.unlink()
                path.unlink()
        self.runner.write_bytes(b"runner")
        self.library.mkdir()
        with self.assertRaises(ValueError):
            self.product()
        self.library.rmdir()
        self.library.touch()
        with self.assertRaises(ValueError):
            self.product()
        self.library.write_bytes(b"tests")
        self.legacy.write_bytes(b"stale")
        with self.assertRaises(ValueError):
            self.product()


if __name__ == "__main__":
    unittest.main()
