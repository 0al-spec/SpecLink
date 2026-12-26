"""Probe one generated Route port and compare two observations around a real host call."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
FIXTURE = ROOT / "Examples/RouteEffects"
NODE = "SPECLINK-SPEC-0028"
SPEC = ROOT / f".specgraph-workspace/specs/nodes/{NODE}.yaml"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    return "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest()


def objects(binary, module):
    # The SwiftPM integrated driver emits one object. The Linux driver uses per-file objects.
    product = binary / (module + ".o")
    if product.is_file():
        return [product]
    files = sorted((binary / (module + ".build")).glob("*.swift.o"))
    require(files, f"Build Host target RouteContracts first: missing {module}")
    return files


def controls(compiler, work):
    source = (FIXTURE / "Pilot.swift").read_text()
    anchor = "    return CheckedRouteSelector(dependencies)"
    require(source.count(anchor) == 1, "Expected one generated dependency consumer")

    def check(label, candidate, wanted):
        path = work / (label + ".swift")
        path.write_text(candidate)
        result = subprocess.run([*compiler, "-typecheck", path], capture_output=True, text=True)
        (work / (label + ".log")).write_text(result.stderr)
        if wanted:
            line = source[:source.index(anchor)].count("\n") + 1
            errors = [line for line in result.stderr.splitlines() if ": error: " in line]
            require(result.returncode == 1 and len(errors) == 1
                    and f"{path.name}:{line}:" in errors[0]
                    and re.search(rf"no member (?:named )?'{wanted}'", errors[0]),
                    f"Unexpected diagnostic for {label}: {result.stderr}")
        else:
            require(result.returncode == 0, f"Control failed: {result.stderr}")

    check("positive", source, "")
    for label, target, member in [("absent-port", "writer", "writer"), ("read-only", "roads", "close")]:
        attempt = f"    dependencies.{target}.close(.coast)\n"
        check(label, source.replace(anchor, attempt + anchor), member)


def verify(work):
    # These expectations come from the fixtures. Never derive coverage from the test witness.
    expected = {
        #                     endpoints        protected writes, other writes, global writes
        "unchanged": ("endpoints_equal", 0, 0, 0),
        "global": ("endpoints_equal", 0, 0, 1),
        "adapter": ("changed", 1, 0, 0),
        "hidden": ("endpoints_equal", 0, 1, 0),
        "restored": ("endpoints_equal", 2, 0, 0),
        "unavailable": ("uncovered", 1, 0, 0),
    }
    rows = json.loads((work / "observations.json").read_bytes())
    witness = json.loads((work / "witness.json").read_bytes())
    require(rows.keys() == witness.keys() == expected.keys(), "Unexpected trial cases")
    operations = set()
    for name, (comparison, protected, other, shared) in expected.items():
        row = rows[name]
        require(set(row) == {"operationID", "routeAgrees", "comparison"} and row["routeAgrees"] is True
                and row["comparison"] == comparison, f"Wrong endpoint diagnostic for {name}")
        require(0 < int(row["operationID"]) < 2**64, f"Invalid operation ID for {name}")
        operations.add(row["operationID"])
        require(witness[name] == {"operationID": row["operationID"], "entries": 1, "captures": 1,
                                  "protectedChanges": protected, "otherChanges": other, "globalChanges": shared},
                f"Unexpected test witness for {name}")
    require(len(operations) == len(expected), "Reused operation ID")
    return rows


def check(binary, work):
    work.mkdir(mode=0o700)
    linked = [obj for module in ("RouteContracts", "SpecLink", "SpecLinkRuntime", "SpecificationCore")
              for obj in objects(binary, module)]
    inputs = [SPEC, ROOT / "Sources/RouteContracts/RouteContracts.swift", ROOT / "Sources/RouteContracts/Catalog.json",
              Path(__file__).resolve(), FIXTURE / "Boundary.swift", FIXTURE / "Pilot.swift"]
    require(SPEC.read_text().splitlines()[0] == "id: " + NODE, "Wrong effects specification")
    pins = {str(path.relative_to(ROOT)): digest(path) for path in inputs}
    products = {str(path.relative_to(binary)): digest(path) for path in linked}
    compiler = ["swiftc", "-swift-version", "6", "-parse-as-library", "-I", binary, "-I", binary / "Modules",
                "-module-cache-path", work / "modules", FIXTURE / "Boundary.swift"]
    controls(compiler, work)
    executable = work / "route-effects"
    subprocess.run([*compiler, FIXTURE / "Pilot.swift", *linked, "-o", executable], cwd=work, check=True)
    subprocess.run([executable], cwd=work, check=True)
    calls = verify(work)
    require(all(digest(path) == pins[str(path.relative_to(ROOT))] for path in inputs), "Trial inputs changed")

    require(all(digest(binary / name) == pin for name, pin in products.items()), "Host objects changed")
    report = {
        "mode": "provider_reported", "admission": "not_evaluated",
        "acceptance": [
            {"pointer": "/acceptance/0", "controls": ["positive", "absent-port", "read-only"],
             "cases": ["global", "hidden", "unchanged", "restored", "unavailable"]},
            {"pointer": "/acceptance/1", "cases": ["adapter", "unchanged"]},
        ],
        "specification": NODE, "inputs": pins, "objects": products, "executable": digest(executable),
        "rule": {"forbidden": "Writing road state during a synchronous CheckedRouteSelector call.",
                 "observed_violation": "changed"},
        "boundary": "Protected coast state immediately before and after a call in an isolated fixture.",
        "compiler": {"scope": "RouteSpec.SelectionDependencies", "positive": "compiled",
                     "absent-port": "writer rejected", "read-only": "roads.close rejected", "global": "compiled"},
        "uncovered": ["global_calls", "adapter_internals", "other_stores", "intervening_writes"],
        "calls": calls,
    }
    (work / "report.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    print(work / "report.json")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bin_path", type=Path)
    parser.add_argument("work", type=Path)
    args = parser.parse_args()
    check(args.bin_path.resolve(), args.work.resolve())
