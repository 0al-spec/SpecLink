"""Run the independent parcel-label trial or replay its retained observations offline."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import uuid

CLIENT = Path(__file__).resolve().parent
DECLARATIONS = ("passport.json", "plan.json", "mapping.json", "Catalog.json",
                "source-lock.json", "sdk-revision.txt", "Package.resolved")
EXPECTED = {"correct": "consistent", "masked": "inconsistent", "gap": "missing_evidence"}
SANDBOX = ("/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)") \
    if sys.platform == "darwin" and Path("/usr/bin/sandbox-exec").is_file() else ()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    return "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest()


def read(path):
    return json.loads(path.read_bytes())


def write(path, value):
    with path.open("x", encoding="utf-8") as stream:
        json.dump(value, stream, indent=2, sort_keys=True)
        stream.write("\n")


def client_sources():
    files = [CLIENT / "Package.swift", CLIENT / "sdk-revision.txt"]
    for folder in ("Sources", "Tests"):
        files.extend((CLIENT / folder).rglob("*.swift"))
    return {str(path.relative_to(CLIENT)): digest(path) for path in files}


def check_install(sdk, tools):
    pin = (CLIENT / "sdk-revision.txt").read_text().strip()
    head = subprocess.check_output(["git", "-C", sdk, "rev-parse", "HEAD"], text=True).strip()
    changed = subprocess.check_output(["git", "-C", sdk, "status", "--porcelain", "--untracked-files=all"])
    require(head == pin and not changed, "Expected the frozen SDK checkout with a clean tree")
    require(read(CLIENT / "Package.resolved")["pins"] == read(sdk / "Host/Package.resolved")["pins"],
            "Resolve the same dependency revisions as the frozen Host")
    subprocess.run(["sh", sdk / "Tools/prepare.sh", "--verify"], check=True)
    return {name: digest(tools / name) for name in ("spec-index", "spec-catalog")}


def pinned_declarations():
    source = read(CLIENT / "source-lock.json")
    catalog = read(CLIENT / "Catalog.json")
    require(client_sources() == source["files"], "Client sources changed relative to the trial pin")
    require(source["revision"] == catalog["sites"][0]["anchor"]["revision"], "Wrong client revision")
    return {name: digest(CLIENT / name) for name in DECLARATIONS}


def run_tests(sdk, tools, root):
    for name, options in (("bound", []), ("filtered", ["standardOrder"])):
        subprocess.run(["sh", sdk / "Tools/run-client-tests.sh", tools, CLIENT, root / name, *options],
                       cwd=CLIENT, check=True)
    check_test_reports(root)


def check_test_reports(root):
    for attempt, status in (("bound", "passed"), ("filtered", "no_result")):
        directory = root / attempt
        report = read(directory / "report.json")
        require(report["testModule"] == "ParcelChecks" and report["criterion"] == "priority-service"
                and report["admission"] == "not_evaluated"
                and report["sourceDigest"] == digest(directory / "snapshot.json")
                and report["xunitDigest"] == digest(directory / "tests.xml")
                and report["identity"]["catalogDigest"] == digest(root / "inputs/Catalog.json")
                and report["findings"] == [{"criterion": "priority-service", "status": status,
                                            "test": "ParcelChecks.printsExpress()",
                                            "obligation": "DispatchSpec.priorityMark"}],
                f"Unexpected {attempt} test evidence")


def request(operation, artifact, inputs):
    return {
        "operationID": operation, "artifactDigest": artifact,
        "revision": read(inputs / "source-lock.json")["revision"],
        "binding": "service-binding", "criterion": "priority-service", "usePlanDigest": digest(inputs / "plan.json"),
        "delivery": {"environment": "local", "platform": "swift-client"},
        "expected": {"decision": "express", "consumer": "express", "output": "express"},
    }


def capture_operations(root, app, reviewer, artifact):
    inputs = root / "inputs"
    # Choose all operation IDs and expectations before making any observation.
    for case in EXPECTED:
        folder = root / case
        folder.mkdir()
        write(folder / "request.json", request(str(uuid.uuid4()).upper(), artifact, inputs))
    for case in EXPECTED:
        folder = root / case
        observed = subprocess.check_output([*SANDBOX, app, case, inputs / "Catalog.json", folder])
        (folder / "label.json").write_bytes(observed)
        output = subprocess.check_output([*SANDBOX, reviewer, inputs, folder])
        (folder / "use.json").write_bytes(output)


def check_operation(root, case, artifact):
    inputs, folder = root / "inputs", root / case
    original = read(folder / "request.json")
    require(original == request(original["operationID"], artifact, inputs), "Unexpected trial question")
    require(read(folder / "label.json") == {
        "off": "EXPRESS", "on": "EXPRESS", "droppedInputs": int(case == "gap"),
        "catalogDigest": digest(inputs / "Catalog.json"),
    }, "Recording changed the result or reported a different drop")
    report = read(folder / "use.json")
    ctx = report["context"]
    require(report["status"] == EXPECTED[case] and report["mode"] == "provider_reported"
            and report["admission"] == "not_evaluated" and ctx["criterion"] == original["criterion"]
            and ctx["operationID"] == original["operationID"] and ctx["artifactDigest"] == artifact
            and ctx["requestDigest"] == digest(folder / "request.json")
            and ctx["planDigest"] == original["usePlanDigest"]
            and ctx["passport"]["digest"] == digest(inputs / "passport.json"), f"Wrong scope for {case}")
    numbers = [1, 3] if case == "gap" else [1, 2, 3]
    require([event["sequence"] for event in report["events"]] == numbers, "Unexpected retained events")
    calls = set()
    for event in report["events"]:
        path = folder / "events" / f"event-{event['sequence']}.json"
        require(event["digest"] == digest(path), "Changed observation")
        calls.add(event["invocationID"].rsplit("-", 1)[0])
    require(len(calls) == 1, "Mixed calls")
    matches = {m["boundary"]: m["value"] for m in report["matches"]}
    wanted = {"decision": "express"}
    if case != "gap":
        wanted["output"] = "EXPRESS"
    if case == "correct":
        wanted["consumer_input"] = "express"
    problems = {
        "correct": [],
        "masked": [{"boundary": "consumer_input", "sequence": 2, "reason": "mismatch",
                    "field": "received_service", "expected": "express", "observed": "standard"}],
        "gap": [{"boundary": "consumer_input", "sequence": 2, "reason": "missing_event"}],
    }
    require(matches == wanted and report["findings"] == problems[case], f"Wrong findings for {case}")
    return original["operationID"], calls.pop()


def files(root, *, skip_manifest=True):
    entries = {}
    for path in root.rglob("*"):
        require(not path.is_symlink(), "Unexpected link in a retained trial")
        if path.is_file() and (not skip_manifest or path != root / "manifest.json"):
            entries[path.relative_to(root).as_posix()] = digest(path)
    return entries


def stage_reviewer(executable, kit):
    # SwiftPM places resources next to this executable, outside the binary.
    kit.mkdir(mode=0o700)
    reviewer = kit / "parcel-review"
    shutil.copy2(executable, reviewer)
    require(digest(executable) == digest(reviewer), "Review executable changed while copying")
    bundles = ("FeaturePassport_FeaturePassport", "swift-json-schema_JSONSchema", "swift-crypto_Crypto")
    for stem in bundles:
        candidates = [executable.parent / (stem + ext) for ext in (".bundle", ".resources")]
        present = [folder for folder in candidates if folder.is_dir()]
        if stem == "swift-crypto_Crypto" and not present:
            continue
        require(len(present) == 1 and not present[0].is_symlink(), f"Missing or ambiguous {stem} resources")
        source = present[0]
        entries = files(source, skip_manifest=False)
        require(entries, f"Empty {stem} resources")
        if stem == "FeaturePassport_FeaturePassport":
            require(any(Path(name).name == "feature-passport.v1.schema.json" for name in entries),
                    "Missing FeaturePassport schema")
        shutil.copytree(source, kit / source.name)
        require(files(kit / source.name, skip_manifest=False) == entries, "Resource changed while copying")
    return reviewer, files(kit, skip_manifest=False)


def check_reviewer(reviewer, expected):
    require(reviewer.name == "parcel-review" and not reviewer.is_symlink() and reviewer.is_file()
            and digest(reviewer) == expected["parcel-review"], "Wrong review executable")
    current = files(reviewer.parent, skip_manifest=False)
    if current != expected:
        changed = sorted(name for name in set(current) | set(expected) if current.get(name) != expected.get(name))
        raise ValueError(f"Missing or changed reviewer resource: {changed[0]}")


def check_all(root, artifact):
    check_test_reports(root)
    operations, calls = zip(*(check_operation(root, case, artifact) for case in EXPECTED))
    require(len(set(operations)) == len(EXPECTED) == len(set(calls)), "Repeated operation or call")
    return dict(zip(EXPECTED, operations))


def repeat_reports(root, reviewer, expected):
    check_reviewer(reviewer, expected)
    for case in EXPECTED:
        result = subprocess.check_output([*SANDBOX, reviewer, root / "inputs", root / case])
        require(result == (root / case / "use.json").read_bytes(), f"Different replay report for {case}")
    check_reviewer(reviewer, expected)


def replay(root, pin, reviewer):
    path = root / "manifest.json"
    require(digest(path) == pin, "Different manifest than the one retained by the caller")
    manifest = read(path)
    require(manifest["version"] == 1 and manifest["files"] == files(root), "Retained file set changed")
    require(manifest["sdk"] == (root / "inputs/sdk-revision.txt").read_text().strip(), "Different SDK revision")
    repeat_reports(root, reviewer, manifest["reviewer"])
    require(check_all(root, manifest["artifact"]) == manifest["operations"], "Operation mismatch")
    require(files(root) == manifest["files"] and digest(path) == pin, "Inputs changed during replay")
    print(json.dumps({"replayed": EXPECTED, "admission": "not_evaluated",
                      "network_denied_to_reviewer": bool(SANDBOX)}, sort_keys=True))


def capture(destination, sdk, tools):
    require(not destination.resolve().is_relative_to(CLIENT) and not destination.resolve().is_relative_to(sdk),
            "Keep trial material outside the source and SDK checkouts")
    destination.mkdir(mode=0o700)
    root = destination / "observations"
    root.mkdir(mode=0o700)
    host = check_install(sdk, tools)
    sources = pinned_declarations()
    inputs = root / "inputs"
    inputs.mkdir()
    for name in DECLARATIONS:
        shutil.copyfile(CLIENT / name, inputs / name)
    require({name: digest(inputs / name) for name in DECLARATIONS} == sources, "Declaration changed while copying")
    os.environ["SPECLINK_CHECKOUT"] = str(sdk)
    subprocess.run([tools / "spec-catalog", "verify-local", "passport.json", "plan.json",
                    "mapping.json", "Catalog.json"], cwd=inputs, check=True)
    (root / "toolchain.txt").write_bytes(subprocess.check_output(["swift", "--version"]))
    for product in ("parcel-run", "parcel-review"):
        subprocess.run(["swift", "build", "--disable-experimental-prebuilts", "--force-resolved-versions",
                        "-j", "4", "--product", product], cwd=CLIENT, check=True)
    binaries = Path(subprocess.check_output(["swift", "build", "--show-bin-path"], cwd=CLIENT, text=True).strip())
    app = binaries / "parcel-run"
    artifact = digest(app)
    reviewer, verification = stage_reviewer(binaries / "parcel-review", destination / "reviewer")
    run_tests(sdk, tools, root)
    check_reviewer(reviewer, verification)
    capture_operations(root, app, reviewer, artifact)
    require(artifact == digest(app), "Executable changed during capture")
    require(check_install(sdk, tools) == host, "Host changed during trial")
    require(pinned_declarations() == sources, "Client changed during trial")
    operations = check_all(root, artifact)
    manifest = {"version": 1, "files": files(root), "host": host, "operations": operations,
                "sdk": (inputs / "sdk-revision.txt").read_text().strip(), "artifact": artifact,
                "reviewer": verification, "network_denied_to_application": bool(SANDBOX)}
    # Re-read the observations in another process before publishing a manifest.
    repeat_reports(root, reviewer, verification)
    require(files(root) == manifest["files"], "Inputs changed during capture")
    path = root / "manifest.json"
    pending = root / "manifest.pending"
    write(pending, manifest)
    pending.rename(path)
    print(json.dumps({"manifest": digest(path), "operations": operations, "findings": EXPECTED,
                      "observations": str(root), "reviewer": str(reviewer)}, sort_keys=True))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    record = actions.add_parser("capture")
    record.add_argument("sdk", type=Path)
    record.add_argument("tools", type=Path)
    record.add_argument("new_directory", type=Path)
    check = actions.add_parser("replay")
    check.add_argument("trial", type=Path)
    check.add_argument("manifest_digest")
    check.add_argument("trusted_reviewer", type=Path)
    args = parser.parse_args()
    if args.action == "capture":
        capture(args.new_directory.absolute(), args.sdk.resolve(strict=True), args.tools.resolve(strict=True))
    else:
        replay(args.trial.resolve(strict=True), args.manifest_digest, args.trusted_reviewer.absolute())


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f"parcel trial: {error}")
