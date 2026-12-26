"""Collect a fresh, local XCTest report against the reviewed architecture mapping."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import uuid
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "Experiments/ArchitectureBinding"
MAPPING = ROOT / "Tools/check-architecture-mapping.py"
SELECTOR = re.compile(r"ArchitectureBindingTests\.[A-Za-z_]\w*/test\w+")
TRUST = "provider_reported"
ADMISSION = "not_evaluated"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return "sha256:" + hashlib.sha256(data).hexdigest()


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT).decode().strip()


def source(validator):
    # CatalogModel is linked into the experiment from the enclosing repository.
    inputs = [PACKAGE / "Package.swift", PACKAGE / "Package.resolved", MAPPING, Path(__file__).resolve()]
    for folder in ("Tests", "Sources", "Fixtures", "Proof"):
        inputs.extend(path for path in (PACKAGE / folder).rglob("*") if path.is_file())
    inputs.extend(path for path in (ROOT / "Sources/CatalogModel").rglob("*") if path.is_file())
    pins = {path.relative_to(ROOT).as_posix(): digest(path.read_bytes()) for path in inputs}
    return {
        "commit": git("rev-parse", "HEAD"), "tree": git("rev-parse", "HEAD^{tree}"),
        "dirty": bool(git("status", "--porcelain", "--untracked-files=normal")),
        "inputs": pins, "validatorDigest": digest(validator.read_bytes()),
    }


def mapping(validator):
    return subprocess.check_output([sys.executable, "-B", MAPPING, "--validator", validator], cwd=ROOT)


def selectors(plan):
    require(plan["kind"] == "architecture_mapping_v1" and plan["trust"] == TRUST
            and plan["admission"] == ADMISSION, "unexpected mapping authority or version")
    expected = set()
    identities = set()
    for row in plan["rows"]:
        key = (row["specID"], row["pointer"])
        require(key not in identities, "duplicate mapping criterion")
        identities.add(key)
        tests = row["selectors"]
        require(isinstance(tests, list) and len(set(tests)) == len(tests)
                and all(SELECTOR.fullmatch(test) for test in tests), "invalid mapping selectors")
        require(row["scope"] == ("xctest" if tests else "private_trial")
                and (tests or row["privateTrialRequired"] is True), "unexpected measurement scope")
        expected.update(tests)
    require(expected, "empty test mapping")
    return expected


def discovery(data):
    names = data.decode().splitlines()
    require(names and all(SELECTOR.fullmatch(name) for name in names), "invalid XCTest discovery")
    require(len(names) == len(set(names)), "duplicate discovered selector")
    return set(names)


def verify_results(discovered, xml, log):
    # SwiftPM's parallel XCTest XML can treat an XCTSkip as a successful process.
    # Require a terminal 'passed' event for each exact selector in verbose output too.
    suites = ET.fromstring(xml)
    require(suites.tag == "testsuites" and len(suites) == 1 and suites[0].tag == "testsuite",
            "unexpected SwiftPM xUnit format")
    suite = suites[0]
    require(suite.get("tests") == str(len(discovered)) and len(suite) == len(discovered),
            "incomplete or filtered XCTest run")
    for node in (suites, suite):
        for field in ("skipped", "errors", "failures", "disabled"):
            require(node.get(field, "0") == "0", f"nonzero {field} count")
    seen = set()
    for case in suite:
        selector = f"{case.get('classname')}/{case.get('name')}"
        require(case.tag == "testcase" and not len(case) and not (case.text or "").strip()
                and set(case.attrib) <= {"classname", "name", "time"}, "unexpected or unsuccessful testcase")
        require(selector in discovered and selector not in seen, f"unexpected or duplicated case {selector}")
        seen.add(selector)
    # Darwin prints '-[Module.Suite method]', corelibs XCTest prints 'Suite.method'.
    passed = set()
    for line in log.decode().splitlines():
        require(not re.match(r"Test Case '.+' (skipped|failed)", line), "skipped or failed test")
        match = re.fullmatch(r"Test Case '(.+)' passed \([0-9.]+ seconds?\)\.?", line)
        if not match:
            continue
        name = match.group(1)
        if name.startswith("-[") and name.endswith("]"):
            name = name[2:-1].replace(" ", "/")
        else:
            name = "/".join(name.rsplit(".", 1))
        if "." not in name:
            name = "ArchitectureBindingTests." + name
        require(name in discovered and name not in passed, f"unexpected or repeated pass {name}")
        passed.add(name)
    require(passed == discovered, "missing XCTest pass event, possibly skipped")


def collect(plan, run_id, report_digest):
    observations = []
    gaps = []
    for row in plan["rows"]:
        if row["selectors"]:
            observations.append({**row, "runID": run_id, "xunitDigest": report_digest,
                                 "result": "observed_pass"})
        if row["privateTrialRequired"]:
            gaps.append({**row, "reason": "private_trial_required"})
    return observations, gaps


def products(directory):
    # SwiftPM BuildParameters.testBinaryRelativePath and testCoverageBinaryRelativePath
    # distinguish a Darwin bundle, a native XCTest executable, and a split Linux runner.
    binary = directory / "ArchitectureBinding"
    runner = directory / "ArchitectureBindingTests-test-runner"
    library = directory / "ArchitectureBindingTests.so"
    candidates = [runner, directory / "ArchitectureBindingTests.xctest",
                  directory / "ArchitectureBindingPackageTests.xctest"]
    layouts = [path for path in candidates if path.exists()]
    if len(layouts) != 1 or (runner in layouts) != library.is_file():
        names = sorted(path.name for path in directory.iterdir() if path.name.startswith("ArchitectureBinding"))
        raise ValueError(f"expected one complete XCTest product, found {names}")
    test = layouts[0]
    result = {"binaryDigest": digest(binary.read_bytes())}
    if test == runner:
        # The launcher loads the adjacent shared object containing the actual tests.
        result["testRunnerDigest"] = digest(runner.read_bytes())
        test = library
    elif test.is_dir():
        test = test / "Contents/MacOS" / test.stem
    result["testBinaryDigest"] = digest(test.read_bytes())
    return result


def check(validator, output, scratch, cache, pattern, expected_commit=None):
    output.mkdir(mode=0o700)
    temp = output / "temporary"
    temp.mkdir()
    env = {**os.environ, "SPECLINK_TEST_TMPDIR": str(temp)}
    before = source(validator)
    if expected_commit is not None:
        require(before["commit"] == expected_commit and not before["dirty"], "expected clean source at CI revision")
    raw = mapping(validator)
    expected = selectors(json.loads(raw))
    (output / "mapping.json").write_bytes(raw)
    options = ["--disable-automatic-resolution", "--scratch-path", scratch,
               "--cache-path", cache, "--disable-swift-testing"]
    swift = ["swift", "test", *options]
    # Discovery builds the locked target once. Run that test bundle immediately.
    listed = subprocess.check_output([*swift, "list"], cwd=PACKAGE, env=env)
    (output / "discovery.txt").write_bytes(listed)
    discovered = discovery(listed)
    require(expected <= discovered, f"missing mapped tests: {sorted(expected - discovered)}")
    location = subprocess.check_output(["swift", "build", *options, "--show-bin-path"],
                                       cwd=PACKAGE, env=env, text=True).strip()
    directory = Path(location).resolve(strict=True)
    require(directory.is_relative_to(scratch) and directory.is_dir(), "unexpected SwiftPM binary directory")
    built = products(directory)
    xml = output / "tests.xml"
    require(not os.path.lexists(xml), "pre-existing xUnit file")
    command = [*swift, "--skip-build", "--verbose", "--parallel", "--xunit-output", xml]
    if pattern is not None:
        command.extend(["--filter", pattern])
    log = output / "tests.log"
    with log.open("xb") as stream:
        result = subprocess.run(command, cwd=PACKAGE, env=env, stdout=stream, stderr=subprocess.STDOUT)
    require(result.returncode == 0, f"swift test failed ({result.returncode}), see tests.log")
    require(xml.is_file() and not xml.is_symlink(), "missing fresh xUnit file")
    data = xml.read_bytes()
    transcript = log.read_bytes()
    verify_results(discovered, data, transcript)
    require(pattern is None, "filtered run cannot supply full evidence")
    require(mapping(validator) == raw, "mapping changed during test run")
    require(source(validator) == before, "source changed during test run")
    require(products(directory) == built, "executable changed during run")
    run_id = str(uuid.uuid4())
    rows, gaps = collect(json.loads(raw), run_id, digest(data))
    report = {
        "kind": "architecture_proof_v1", "trust": TRUST, "admission": ADMISSION,
        "runID": run_id, **built, "source": before, "verifiedMappingDigest": digest(raw),
        "discoveryDigest": digest(listed), "xunitDigest": digest(data), "logDigest": digest(transcript),
        "swiftVersion": subprocess.check_output(["swift", "--version"], text=True).strip(),
        "unmappedTests": sorted(discovered - expected), "executed": len(discovered), "observations": rows, "gaps": gaps,
    }
    pending = output / "report.pending"
    pending.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    os.link(pending, output / "report.json")
    pending.unlink()
    print(f"{len(discovered)} XCTest passes, {len(rows)} public observations, {len(gaps)} private trial gaps")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--validator", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path, help="new local evidence directory")
    parser.add_argument("--scratch-path", required=True, type=Path)
    parser.add_argument("--cache-path", required=True, type=Path)
    parser.add_argument("--expect-commit", help="require a clean checkout at this CI revision")
    parser.add_argument("--filter", help="negative control only, never publishes evidence")
    args = parser.parse_args()
    try:
        check(args.validator.resolve(), args.output.absolute(), args.scratch_path.resolve(),
              args.cache_path.resolve(), args.filter, args.expect_commit)
    except (ValueError, KeyError, TypeError, OSError, ET.ParseError, subprocess.CalledProcessError) as error:
        sys.exit(f"architecture proof refused: {error}")
