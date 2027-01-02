"""Run the public player client and its Swift Testing checks. Target is a syntax-only sketch."""

import argparse
import json
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "Examples/PlayerResume"

# Fixed observations in milliseconds. A later good frame never replaces the first.
EXPECTED = """case=normal source=api unit=ms expected=42000 decision=42000 input=42000 first=42000 later=none transfer=aligned verdict=met
case=restart source=api unit=ms expected=42000 decision=42000 input=42000 first=0 later=42000 transfer=aligned verdict=violated
case=known-zero source=player unit=ms expected=0 decision=0 input=0 first=0 later=none transfer=aligned verdict=met
case=recovery-17 source=player unit=ms expected=42000 decision=42000 input=0 first=42000 later=none transfer=changed verdict=met
case=lost source=api unit=ms expected=42000 decision=42000 input=42000 first=unknown later=42000 transfer=aligned verdict=unknown"""

# Require passing results, including each reviewed group, not just test discovery.
REQUIRED = {
    "ScenarioGeneratorTests": {"checkedProjectionKeepsBothAddresses()", "staleSources()"},
    "PlayerResumeTests": {"scenarioKeys()", "firstFrame()"},
    "ReviewedResumeTests": {
        "reviewedInventory()", "reviewedRegression()", "reviewedKnown()", "reviewedLoss()", "reviewedBoundary()",
    },
}


def check_sources(package):
    targets = {target["name"]: target for target in package["targets"]}
    current = targets["Current"]
    if current["type"] != "executable" or current["path"] != "." or "Current.swift" not in current["sources"]:
        raise ValueError("SwiftPM must build Current.swift as the Current executable")
    for target in targets.values():
        for file in target.get("sources", []):
            if (PACKAGE / target["path"] / file).resolve() == (PACKAGE / "Target.swift").resolve():
                raise ValueError(f"Target.swift was included in {target['name']}")
    if "GenerateSpecScenarios" not in targets["PlayerResumeTests"].get("product_dependencies", []):
        raise ValueError("PlayerResumeTests must exercise the scenario generation plugin")


def check_output(output):
    if output.splitlines() != EXPECTED.splitlines():
        raise ValueError(f"Unexpected Player.resume() observations:\n{output}")


def check_tests(path):
    report = ET.parse(path)
    observed = set()
    for suite in report.iter("testsuite"):
        if any(int(suite.get(key, 0)) for key in ("errors", "failures", "skipped")):
            raise ValueError("Swift Testing reported an error, failure or skip")
    for case in report.iter("testcase"):
        if any(case.find(tag) is not None for tag in ("skipped", "failure", "error")):
            raise ValueError(f"Unsuccessful Swift test: {case.get('name')}")
        # Swift Testing may qualify the suite with its module.
        identity = (case.attrib["classname"].split(".")[-1], case.attrib["name"])
        if identity in observed:
            raise ValueError(f"Duplicate Swift test: {identity}")
        observed.add(identity)
    missing = {(suite, test) for suite, names in REQUIRED.items() for test in names} - observed
    if missing:
        raise ValueError(f"Missing player tests: {sorted(missing)}")
    print(f"Verified {len(observed)} Swift tests, including scenario generation and reviewed bindings.")


def check(scratch, cache):
    if scratch == cache or any(path.is_relative_to(ROOT) for path in (scratch, cache)):
        raise ValueError("Use separate scratch and cache directories outside the checkout")
    scratch.mkdir(parents=True, exist_ok=True)
    flags = ["--package-path", PACKAGE, "--scratch-path", scratch, "--cache-path", cache,
             "--force-resolved-versions", "--disable-experimental-prebuilts", "-j", "4"]
    subprocess.run(["swiftc", "-parse", PACKAGE / "Target.swift"], check=True)
    description = subprocess.check_output(["swift", "package", *flags, "describe", "--type", "json"])
    check_sources(json.loads(description))
    build = ["swift", "build", *flags, "--product", "Current"]
    subprocess.run(build, check=True)
    binary = Path(subprocess.check_output([*build, "--show-bin-path"], text=True).strip()) / "Current"
    output = subprocess.check_output([binary], text=True)
    print(output, end="")
    check_output(output)
    # A reused scratch directory may contain reports from an earlier successful invocation.
    with tempfile.TemporaryDirectory(dir=scratch) as work:
        report = Path(work) / "tests.xml"
        subprocess.run(["swift", "test", *flags, "--disable-xctest", "--xunit-output", report], check=True)
        check_tests(report)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scratch-path", type=Path, required=True)
    parser.add_argument("--cache-path", type=Path, required=True)
    args = parser.parse_args()
    try:
        check(args.scratch_path.resolve(), args.cache_path.resolve())
    except (ValueError, KeyError, OSError, ET.ParseError, subprocess.CalledProcessError) as error:
        parser.error(str(error))
