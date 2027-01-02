"""Run the public player client and its Swift Testing checks. Target is a syntax-only sketch."""

import argparse
import json
from pathlib import Path
import re
import subprocess
import sys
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
    "PlaybackBridgeTests": {"historyScope()", "differentVideo()", "firstFrame()", "generatedSDK()"},
    "SpecOntologyTests": {"declarations()", "normalizedModelAndInputs()", "compilableForeignRelation()"},
    "CurrentUsageTests": {"liveAdapterCalls()", "bypassedPresentation()", "unusedResumption()"},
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
    if ("PlaybackModel" not in current.get("target_dependencies", [])
            or "GeneratePlaybackOntology" not in targets.get("PlaybackModel", {}).get("target_dependencies", [])
            or "ontologyc" not in targets.get("GeneratePlaybackOntology", {}).get("product_dependencies", [])):
        raise ValueError("Current must use PlaybackModel with the ontologyc generation plugin")


def check_compiler(package, lock):
    """Require the same immutable source for the plugin and the preflight."""
    origin = "https://github.com/0al-spec/Ontology.git"
    pins = [pin for pin in lock["pins"] if pin["identity"] == "ontology"]
    dependencies = [dep for dep in package["dependencies"] if dep["identity"] == "ontology"]
    if len(pins) != 1 or len(dependencies) != 1:
        raise ValueError("Expected a single direct Ontology dependency and lock entry")
    pin, dependency = pins[0], dependencies[0]
    revision = pin["state"].get("revision", "")
    if (pin["kind"] != "remoteSourceControl" or pin["location"] != origin
            or not re.fullmatch(r"[0-9a-f]{40}", revision)
            or dependency["type"] != "sourceControl" or dependency["url"] != origin
            or dependency["requirement"].get("revision") != [revision]):
        raise ValueError(f"Pin {origin} to its reviewed Package.resolved revision")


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


def check_ontology(flags, scratch):
    # Use the Player's locked graph for both tools. Compile into a new directory
    # even on incremental builds, before a broken bridge can stop Current compiling.
    with tempfile.TemporaryDirectory(dir=scratch) as work:
        ir = Path(work) / "ontology.normalized.json"
        compiler = ["swift", "run", *flags, "ontologyc", "compile", PACKAGE / "Ontology/package.yaml",
                    "--target", "swift", "--out", work]
        generated = subprocess.run(compiler, cwd=ROOT, stdout=sys.stderr)
        ready = generated.returncode == 0 and ir.is_file() and not ir.is_symlink()
        checker = ["swift", "run", *flags, "spec-ontology", ir if ready else "--generation-failed"]
        result = subprocess.run(checker, cwd=ROOT, stdout=subprocess.PIPE, text=True)
        if result.returncode or not ready:
            print(result.stdout, end="", flush=True)
            raise ValueError("Fix the Player ontology findings before building Current")
        report = json.loads(result.stdout)
        expected = dict(status="matched", required=2, matched=2, invalid=0, gaps=0, unresolved=0)
        if not isinstance(report, dict) or any(report.get(key) != value for key, value in expected.items()):
            raise ValueError("Expected two checked Player bindings")
        bindings = report.get("bindings", [])
        addresses = {row.get("address") for row in bindings if isinstance(row, dict) and row.get("state") == "matched"}
        if len(bindings) != 2 or len(addresses) != 2 or not all(addresses):
            raise ValueError("Expected a distinct matched finding for each Player binding")
        return report


def build_current(build, ontology):
    try:
        subprocess.run(build, check=True, stdout=sys.stderr)
    except subprocess.CalledProcessError as error:
        print(json.dumps(dict(status="needs_rework", stage="Current", ontology=ontology,
                              diagnostic="Fix the Swift build errors above and rebuild Current.")), flush=True)
        raise ValueError("Current failed to build after the binding checks") from error
    print(json.dumps(ontology), flush=True)


def check(scratch, cache):
    if scratch == cache or any(path.is_relative_to(ROOT) for path in (scratch, cache)):
        raise ValueError("Use separate scratch and cache directories outside the checkout")
    scratch.mkdir(parents=True, exist_ok=True)
    flags = ["--package-path", PACKAGE, "--scratch-path", scratch, "--cache-path", cache,
             "--force-resolved-versions", "--disable-experimental-prebuilts", "-j", "4"]
    description = subprocess.check_output(["swift", "package", *flags, "describe", "--type", "json"])
    package = json.loads(description)
    check_sources(package)
    check_compiler(package, json.loads((PACKAGE / "Package.resolved").read_bytes()))
    ontology = check_ontology(flags, scratch)
    subprocess.run(["swiftc", "-parse", PACKAGE / "Target.swift"], check=True)
    build = ["swift", "build", *flags, "--product", "Current"]
    build_current(build, ontology)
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
