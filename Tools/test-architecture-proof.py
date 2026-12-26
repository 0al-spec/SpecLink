"""Negative controls for the architecture runner. No checkout changes or Swift builds."""

import json
from pathlib import Path
import runpy
from tempfile import TemporaryDirectory
import unittest

proof = runpy.run_path(str(Path(__file__).with_name("check-architecture-proof.py")))
CASE = "ArchitectureBindingTests.BindingTests/testOne"
OTHER = "ArchitectureBindingTests.OtherTests/testOne"
PASS = b"Test Case '-[ArchitectureBindingTests.BindingTests testOne]' passed (0.001 seconds).\n"
LINUX = b"Test Case 'OtherTests.testOne' passed (0.001 seconds)\n"


def xml(*methods):
    body = ""
    for name in methods:
        suite, method = name.split("/")
        body += f'<testcase classname="{suite}" name="{method}"></testcase>'
    return f'<testsuites><testsuite tests="{len(methods)}" errors="0" failures="0">{body}</testsuite></testsuites>'.encode()


class ProofTests(unittest.TestCase):
    def test_exact_darwin_and_corelibs_pass_events(self):
        proof["verify_results"]({CASE, OTHER}, xml(OTHER, CASE), PASS + LINUX)
        for transcript in (b"", PASS + PASS, PASS + LINUX.replace(b"passed", b"skipped")):
            with self.assertRaises(ValueError):
                proof["verify_results"]({CASE, OTHER}, xml(CASE, OTHER), transcript)

    def test_filtered_duplicate_and_wrong_module(self):
        for data in (xml(CASE), xml(CASE, CASE), xml(CASE, OTHER.replace("ArchitectureBindingTests", "Other"))):
            with self.assertRaises(ValueError):
                proof["verify_results"]({CASE, OTHER}, data, PASS + LINUX)
        with self.assertRaises(ValueError):
            proof["discovery"]((CASE + "\n" + CASE).encode())

    def test_non_passing_or_ambiguous_xml(self):
        for marker in (b"<skipped/>", b"<failure/>", b"<error/>"):
            with self.assertRaises(ValueError):
                proof["verify_results"]({CASE}, xml(CASE).replace(b"</testcase>", marker + b"</testcase>"), PASS)
        with self.assertRaises(ValueError):
            proof["verify_results"]({CASE}, xml(CASE).replace(b'errors="0"', b'errors="1"'), PASS)

    def test_criterion_links_retain_private_gaps(self):
        row = dict(specID="example", pointer="/acceptance/0", criterion="binding", revision="revision",
                   operation="M5.bind", binding="binding", reportKind="static_binding",
                   privateTrialRequired=True, scope="xctest", selectors=[CASE])
        plan = dict(kind="architecture_mapping_v1", trust="provider_reported", admission="not_evaluated",
                    rows=[row, {**row, "pointer": "/acceptance/1", "scope": "private_trial", "selectors": []}])
        self.assertEqual(proof["selectors"](plan), {CASE})
        hits, gaps = proof["collect"](plan, "run", "digest")
        self.assertEqual(hits, [{**row, "runID": "run", "xunitDigest": "digest", "result": "observed_pass"}])
        self.assertEqual(len(gaps), 2)
        plan["rows"].append(row)
        with self.assertRaises(ValueError):
            proof["selectors"](plan)

    def test_darwin_bundle_and_legacy_linux_executable(self):
        with TemporaryDirectory() as work:
            directory = Path(work)
            (directory / "ArchitectureBinding").write_bytes(b"cli")
            legacy = directory / "ArchitectureBindingPackageTests.xctest"
            legacy.write_bytes(b"tests")
            expected = {"binaryDigest": proof["digest"](b"cli"), "testBinaryDigest": proof["digest"](b"tests")}
            self.assertEqual(proof["products"](directory), expected)
            legacy.unlink()
            mac = directory / "ArchitectureBindingTests.xctest/Contents/MacOS"
            mac.mkdir(parents=True)
            (mac / "ArchitectureBindingTests").write_bytes(b"tests")
            self.assertEqual(proof["products"](directory), expected)

    def test_swiftbuild_linux_pins_launcher_and_loaded_tests(self):
        with TemporaryDirectory() as work:
            directory = Path(work)
            (directory / "ArchitectureBinding").write_bytes(b"cli")
            launcher = directory / "ArchitectureBindingTests-test-runner"
            library = directory / "ArchitectureBindingTests.so"
            launcher.write_bytes(b"launcher")
            with self.assertRaisesRegex(ValueError, "complete XCTest product"):
                proof["products"](directory)
            library.write_bytes(b"tests")
            first = proof["products"](directory)
            self.assertEqual(first["testRunnerDigest"], proof["digest"](b"launcher"))
            self.assertEqual(first["testBinaryDigest"], proof["digest"](b"tests"))
            library.write_bytes(b"replacement")
            self.assertNotEqual(first, proof["products"](directory))
            library.write_bytes(b"tests")
            launcher.write_bytes(b"other")
            self.assertNotEqual(first, proof["products"](directory))
            (directory / "ArchitectureBindingPackageTests.xctest").write_bytes(b"stale")
            with self.assertRaisesRegex(ValueError, "complete XCTest product"):
                proof["products"](directory)

    def test_refuse_reusing_previous_output(self):
        with TemporaryDirectory() as directory:
            old = Path(directory) / "report.json"
            old.write_text(json.dumps({"old": True}))
            with self.assertRaises(FileExistsError):
                proof["check"](None, Path(directory), None, None, None)
            self.assertEqual(json.loads(old.read_bytes()), {"old": True})


if __name__ == "__main__":
    unittest.main()
