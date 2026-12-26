"""Exercise the draft trial boundary with the actual host tools and Swift declarations."""

import argparse
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import re
from shutil import copytree
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
EXAMPLE = ROOT / "Examples/RouteContracts"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def run(*args, rejection=None):
    command = subprocess.run(args, cwd=ROOT, text=True, capture_output=True)
    if rejection:
        require(command.returncode == 1 and not command.stdout and rejection in command.stderr,
                f"Unexpected rejection for {args}: {command.stderr}")
    elif command.returncode:
        raise ValueError(command.stderr)
    return command.stdout


def write(path, document):
    data = (json.dumps(document, indent=2) + "\n").encode()
    path.write_bytes(data)
    return "sha256:" + hashlib.sha256(data).hexdigest()


def lifecycle(cli, work, passport, mapping, native):
    """Change only private copies. Node review never admits a draft trial."""
    workspace = work / "workspace"
    workspace.mkdir()
    original = ROOT / ".specgraph-workspace"
    config = "specgraph.project.yaml"
    (workspace / config).write_bytes((original / config).read_bytes())
    fp = json.loads(passport.read_bytes())
    locator = fp["spec"]["contract_refs"][0]["locator"]
    node = workspace / locator["node_file"]
    node.parent.mkdir(parents=True)
    source = (original / locator["node_file"]).read_bytes()
    saved = work / "phase-passport.json"
    output = work / "phase-catalog.json"
    phases = ("specified", "linked", "reviewed")
    for index, phase in enumerate(phases):
        raw, count = re.subn(rb"(?m)^status: [a-z]+$", b"status: " + phase.encode(), source)
        require(count == 1, "Expected one status in the Route node")
        node.write_bytes(raw)
        revision = "sha256:" + hashlib.sha256(raw).hexdigest()
        locator.update(spec_sha256=revision, review_state=phase)
        write(saved, fp)
        run(cli, "generate-trial", workspace, saved, mapping, output, *native)
        data = json.loads(output.read_bytes())
        trial = data["trial"]
        require(data["mode"] == "specgraph_trial" and data.get("contract") is None
                and trial["reviewState"] == phase and trial["revision"] == revision
                and trial["gateState"] == "none" and trial["admission"] == "not_evaluated",
                f"Wrong projection of {phase} node")

        # Relabeling the passport must fail even when the byte pin is correct.
        other = phases[index - 1]
        locator.update(review_state=other)
        write(saved, fp)
        run(cli, "generate-trial", workspace, saved, mapping, work / "wrong-state.json",
            rejection=f"Expected the {other} spec")

    # A reviewed node still has an explicit trial locator. Pinned and native modes must reject
    # it even with a compatible single-criterion mapping and no claim of trial in the mapping.
    locator.update(review_state="reviewed")
    write(saved, fp)
    legacy = json.loads((ROOT / "Examples/Route/mapping.json").read_bytes())
    names = json.loads(mapping.read_bytes())
    legacy.update(element=names["element"], criterion=names["pointers"][0]["id"])
    path = work / "legacy.json"
    write(path, legacy)
    run(cli, "generate", workspace, saved, path, work / "legacy-catalog.json", rejection="Trial locator fields")
    legacy.update(native={"profile": "bdd_scenarios_v1", "capabilitiesDigest": "sha256:" + "0" * 64})
    write(path, legacy)
    run(cli, "generate-native", workspace, saved, path, mapping, work / "native-catalog.json",
        sys.executable, work, rejection="Trial locator fields")

    # Keep the reviewed status and repin the exact changed bytes so only the gate can reject this run.
    gated = copytree(workspace, work / "pending-workspace")
    pending, count = re.subn(rb"(?m)^gate_state: none$", b"gate_state: review_pending", node.read_bytes())
    require(count == 1, "Expected one inactive gate on the reviewed Route node")
    (gated / locator["node_file"]).write_bytes(pending)
    locator.update(spec_sha256="sha256:" + hashlib.sha256(pending).hexdigest())
    candidate = work / "pending-passport.json"
    write(candidate, fp)
    blocked = work / "pending-gate.json"
    run(cli, "generate-trial", gated, candidate, mapping, blocked, *native, rejection="Expected an ungated trial")
    require(not blocked.exists(), "A pending gate produced a trial catalog")


def check(bin_path, work, native):
    cli, index = bin_path / "spec-catalog", bin_path / "spec-index"
    passport, mapping, catalog = [EXAMPLE / file for file in ("passport.json", "mapping.json", "Catalog.json")]
    node = ".specgraph-workspace"
    run(cli, "verify-trial", node, passport, mapping, catalog, *native)
    lifecycle(cli, work, passport, mapping, native)
    source = "Sources/RouteContracts/RouteContracts.swift"
    links = json.loads(run(index, catalog, source, "Tests/RouteContractTests/RouteContractTests.swift"))
    procedures = [link for link in links if link["kind"] == "scope"]
    require(len(procedures) == 1 and procedures[0]["symbol"] == "CheckedRouteSelector.callAsFunction"
            and len([link for link in links if link["kind"] == "verifies"]) == 7, "Wrong Route bindings")
    run(index, "Catalog.json", source, rejection="site.anchor mismatch")

    def reject(label, mutation, reason, repin=False):
        case = work / label
        case.mkdir()
        fp = json.loads(passport.read_bytes())
        names = json.loads(mapping.read_bytes())
        locator = fp["spec"]["contract_refs"][0]["locator"]
        mutation(names, locator)
        digest = write(case / "mapping.json", names)
        if repin:
            # Reach structural checks even if both candidate inputs agree on the same bad mapping.
            locator["mapping_sha256"] = digest
            locator["pointers"] = deepcopy(names["pointers"])
        write(case / "passport.json", fp)
        output = case / "Catalog.json"
        run(cli, "generate-trial", node, case / "passport.json", case / "mapping.json", output,
            rejection=reason)
        require(not output.exists(), f"Rejected projection produced a catalog for {label}")

    reject("status", lambda _, pin: pin.update(review_state="approved"), "Trial locator")
    reject("stale-node", lambda _, pin: pin.update(spec_sha256="sha256:" + "0" * 64), "contract.revision")
    reject("stale-mapping", lambda names, _: names["obligations"][0].update(criterion="eligible-result"),
           "Trial locator")
    reject("mixed-profile", lambda names, _: names.update(native={}), "mapping fields", repin=True)
    reject("duplicate-pointer", lambda names, _: names["pointers"][1].update(pointer="/acceptance/0"),
           "unique criteria", repin=True)
    reject("foreign-scenario", lambda names, _: names["pointers"][1]["scenarios"].append("DEMO-ROUTE-001"),
           "exact acceptance", repin=True)
    print("Verified three trial phases, exact status and revision pins, reviewed-profile isolation and Route binding.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bin_path", type=Path)
    parser.add_argument("work", type=Path)
    parser.add_argument("--native", nargs=2, type=Path, metavar=("PYTHON", "SPECGRAPH"), default=[])
    args = parser.parse_args()
    args.work.mkdir(mode=0o700)
    check(args.bin_path.resolve(), args.work.resolve(), [path.absolute() for path in args.native])
