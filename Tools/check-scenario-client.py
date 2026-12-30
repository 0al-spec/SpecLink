"""Use Lane's public SwiftPM targets to test scenario and obligation bindings side by side."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
LANE = ROOT / "Examples/Lane"
EXAMPLE = LANE / "Adoption/Scenarios"


def digest(path):
    return "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def stage(work, checkout):
    client = work / "Lane"
    client.mkdir(parents=True)
    (work / "Developer").symlink_to(checkout / "Developer", target_is_directory=True)
    for folder in ("Sources", "Tests"):
        shutil.copytree(LANE / folder, client / folder)
    for name in ("Catalog.json", "mapping.json", "plan.json", "passport.json"):
        shutil.copyfile(LANE / name, client / name)
    shutil.copyfile(EXAMPLE / "Package.swift.in", client / "Package.swift")
    shutil.copyfile(LANE / "Adoption/Developer.resolved", client / "Package.resolved")
    shutil.copyfile(EXAMPLE / "LaneScenarioTests.swift", client / "Tests/LaneChecks/LaneScenarioTests.swift")
    for name in ("Lane.yaml", "SpecScenarios.json"):
        shutil.copyfile(EXAMPLE / name, client / name)
    return client


def check(args):
    checkout = Path(os.environ.get("SPECLINK_CHECKOUT", ROOT)).resolve(strict=True)
    work = args.work.resolve()
    require(not work.exists() and not work.is_relative_to(ROOT) and not work.is_relative_to(checkout),
            "Choose a fresh work directory outside both checkouts")
    client = stage(work, checkout)
    scratch = args.scratch_path.resolve()
    tools = checkout / "Developer"
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0")

    def run(*command, reject=""):
        result = subprocess.run(command, cwd=client, env=env, capture_output=True)
        if reject:
            require(result.returncode == 1 and not result.stdout and reject in result.stderr.decode(),
                    f"Expected refusal: {reject}. Received {result.stderr[-500:]!r}")
        elif result.returncode:
            raise ValueError(f"{command[0]} {command[1]} failed: {(result.stderr + result.stdout)[-3000:]!r}")
        return result.stdout

    def swift(package, action, *flags):
        build = scratch / ("swiftpm" if package == tools else "Lane")
        return run("swift", action, "--package-path", package, "--scratch-path", build,
                   "--cache-path", args.cache_path.resolve(), "--force-resolved-versions", *flags)

    for product in ("spec-index", "spec-scenarios"):
        swift(tools, "build", "--disable-experimental-prebuilts", "-j", "4", "--product", product)
    binary = Path(swift(tools, "build", "--show-bin-path").decode().strip())
    inputs = client / "SpecScenarios.json"
    run(binary / "spec-scenarios", "--outcome-catalog", inputs, reject="scenario configuration has no outcome profile")
    package, snapshot = work / "package.json", work / "snapshot.json"
    package.write_bytes(swift(client, "package", "describe", "--type", "json"))

    def index(action, *files, reject=""):
        return run(binary / "spec-index", "--client-" + action, client, package, "Catalog.json", *files, reject=reject)

    snapshot.write_bytes(index("snapshot"))
    captured = json.loads(snapshot.read_bytes())
    links = captured["scenarioLinks"]
    require(len(links) == 2 and {(row["reference"], row["scenario"], row["symbol"]) for row in links} == {
        ("LaneSpec.scenarios.validPass", "LANE-CHOOSE-0001-PRIORITY", "validPassChoosesPriority"),
        ("LaneSpec.scenarios.invalidPass", "LANE-CHOOSE-0001-STANDARD", "invalidPassChoosesStandard")
    }, "Missing or crossed scenario bindings")
    require(all(row["node"] == "LANE-SPEC-0001" and row["acceptance"] == "/acceptance/0" for row in links),
            "Wrong node or acceptance pointer")
    for file in ("SpecScenarios.json", "Lane.yaml", "passport.json", "Sources/LaneKit/Lane.swift"):
        require(captured["scenarioSources"][file] == digest(client / file), f"Unpinned input: {file}")

    for label, state, flags in (("all", "passed", []),
                                ("scenario", "no_result", ["--filter", "validPassChoosesPriority"])):
        xml = work / (label + ".xml")
        swift(client, "test", "--disable-experimental-prebuilts", "--disable-xctest", "-j", "4",
              "--xunit-output", xml, *flags)
        names = {case.attrib["name"] for case in ET.parse(xml).iter("testcase")}
        if flags:
            require(names == {"validPassChoosesPriority()"}, "Expected just the priority scenario")
        else:
            require({"validPassChoosesPriority()", "invalidPassChoosesStandard()", "directsValidPass()"} <= names,
                    "Missing Lane tests")
        data = index("report", snapshot, xml)
        (work / (label + ".json")).write_bytes(data)
        report = json.loads(data)
        require(report["admission"] == "not_evaluated" and report["criterion"] == "queue-choice" and
                [(row["obligation"], row["status"], row.get("test")) for row in report["findings"]] == [
                    ("LaneSpec.validPass", state, "LaneChecks.directsValidPass()"),
                    ("LaneSpec.expiredPass", "missing_binding", None)
                ], f"Changed obligations in {label}")

    tests = client / "Tests/LaneChecks/LaneScenarioTests.swift"
    current = inputs.read_bytes()
    inputs.write_bytes(current + b" ")
    index("report", snapshot, xml, reject="changed during testing")
    inputs.write_bytes(current)

    original = tests.read_text()
    tests.write_text(original.replace("LaneSpec.scenarios.validPass", "LaneSpec.scenarios.unknown"))
    index("snapshot", reject="unknown scenario key")
    index("report", snapshot, xml, reject="unknown scenario key")
    tests.write_text(original)

    # Refresh the digest for each substitution. A stale digest must not mask the owner check.
    config = json.loads(inputs.read_bytes())
    source = client / config["declaration"]["path"]
    body, marker = source.read_text(), "@SpecObject(LaneSpec.choose)"
    foreign = marker + "\nstruct AnotherOwner { func callAsFunction(_ value: Int) -> Int { value } }\n"
    for name, replacement in (("comment", "// " + marker), ("foreign", foreign)):
        source.write_text(body.replace(marker, replacement))
        config["declaration"]["digest"] = digest(source)
        inputs.write_text(json.dumps(config))
        output = work / (name + ".swift")
        run(binary / "spec-scenarios", inputs, output, reject=marker + " on ChooseLane")
        require(not output.exists(), f"Generated Swift for {name}")
    source.write_text(body)
    inputs.write_bytes(current)
    print("Lane: two scenarios, unchanged obligations, filtered no_result, no Outcome profile, four rejected substitutions")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    parser.add_argument("--scratch-path", type=Path, required=True)
    parser.add_argument("--cache-path", type=Path, required=True)
    check(parser.parse_args())
