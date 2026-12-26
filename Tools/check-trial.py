"""Exercise the specified-trial boundary with the actual host tools and Swift declarations."""

import argparse
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import subprocess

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


def check(bin_path, work):
    cli, index = bin_path / "spec-catalog", bin_path / "spec-index"
    passport, mapping, catalog = [EXAMPLE / file for file in ("passport.json", "mapping.json", "Catalog.json")]
    node = ".specgraph-workspace"
    run(cli, "verify-trial", node, passport, mapping, catalog)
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

    reject("status", lambda _, pin: pin.update(review_state="reviewed"), "Trial locator")
    reject("stale-node", lambda _, pin: pin.update(spec_sha256="sha256:" + "0" * 64), "contract.revision")
    reject("stale-mapping", lambda names, _: names["obligations"][0].update(criterion="eligible-result"),
           "Trial locator")
    reject("mixed-profile", lambda names, _: names.update(native={}), "mapping fields", repin=True)
    reject("duplicate-pointer", lambda names, _: names["pointers"][1].update(pointer="/acceptance/0"),
           "unique criteria", repin=True)
    reject("foreign-scenario", lambda names, _: names["pointers"][1]["scenarios"].append("DEMO-ROUTE-001"),
           "exact acceptance", repin=True)
    print("Verified checked Route binding and rejected the demo catalog and six invalid trial projections.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bin_path", type=Path)
    parser.add_argument("work", type=Path)
    args = parser.parse_args()
    args.work.mkdir(mode=0o700)
    check(args.bin_path.resolve(), args.work.resolve())
