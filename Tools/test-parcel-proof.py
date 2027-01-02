"""Check test product layouts and diagnostic validation without a Swift compiler."""

from pathlib import Path
import runpy
from subprocess import CompletedProcess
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


class CompilerTests(unittest.TestCase):
    expected = "value of type 'PrintJob' has no member 'templates'"
    row = "Forbidden.swift:3:81: error: " + expected

    def check(self, stderr, code=1, expected=expected, stdout=""):
        result = CompletedProcess(["swiftc"], code, stdout=stdout, stderr=stderr)
        proof["check_compilation"](result, expected, 3)

    def test_known_expression_and_qualified_types(self):
        self.check("", code=0, expected="")
        self.check(self.row)
        self.check(self.row.replace("PrintJob", "ParcelKit.PrintJob") + "\nForbidden.swift:3:5: note: definition")

    def test_unrelated_failures_and_false_matches(self):
        for row in ("", self.row.replace(":3:", ":2:"), "Other" + self.row, "note: " + self.row,
                    self.row.replace("PrintJob", "DispatchSpec.SelectionDependencies"),
                    self.row.replace("templates", "save"), self.row + " extra",
                    self.row + "\nModule.swift:1:7: error: unrelated failure",
                    self.row.replace(": error:", ": warning:")):
            with self.subTest(row=row), self.assertRaises(ValueError):
                self.check(row)
        for code in (0, 2, -9):
            with self.subTest(status=code), self.assertRaises(ValueError):
                self.check(self.row, code=code)

    def test_a_second_error_on_stdout_or_a_broken_positive_control_fails(self):
        with self.assertRaises(ValueError):
            self.check(self.row, stdout="error: unexpected failure")
        with self.assertRaises(ValueError):
            self.check(self.row, expected="")
        with self.assertRaises(ValueError):
            self.check("", expected="", code=0, stdout="error: bad module")

    def test_only_bounded_diagnostics_reach_ci(self):
        secret = "/private/path/with-user-input"
        failure = f"{secret}/Test.swift:2:3: error: no such module '{secret}'\n" * 50
        with self.assertRaisesRegex(ValueError, "no such module") as caught:
            self.check(failure, expected="")
        context = str(caught.exception)
        self.assertNotIn(secret, context)
        self.assertLess(len(context), 400)


if __name__ == "__main__":
    unittest.main()
