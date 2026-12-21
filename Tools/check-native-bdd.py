"""Exercise an explicit SpecGraph reader and a generated Swift port on a disposable Route copy."""

import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROUTE = Path(__file__).resolve().parents[1] / "Examples/Route"


def digest(path: Path) -> str:
    return "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest()


def write(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, sort_keys=True) + "\n", encoding="utf-8")


def expect_failure(command: list, reason: str) -> None:
    status = subprocess.run(command, capture_output=True, text=True)
    if status.returncode == 0 or reason not in status.stderr:
        raise RuntimeError(f"Expected failure with {reason!r}, got {status.stderr}")


def check(directory: Path, tools: Path, specgraph: Path) -> None:
    workspace = directory / "Workspace"
    shutil.copytree(ROUTE / "Workspace", workspace)
    node = workspace / "specs/nodes/DEMO-SPEC-0001.yaml"
    passport, mapping, ports, catalog = [
        directory / name for name in ["passport.json", "mapping.json", "ports.json", "Catalog.json"]
    ]
    original = node.read_text()
    native = original.replace("      requires: [roads.read]\n", "")
    command = [tools / "spec-catalog", "generate-native", workspace, passport, mapping, ports,
               catalog, sys.executable, specgraph]
    legacy = [tools / "spec-catalog", "generate", workspace, passport, mapping, catalog]

    def pin(source: str) -> None:
        node.write_text(source)
        spec = json.loads((ROUTE / "passport.json").read_bytes())
        locator = spec["spec"]["contract_refs"][0]["locator"]
        locator["spec_sha256"] = digest(node)
        write(passport, spec)
        names = json.loads((ROUTE / "mapping.json").read_bytes())
        write(ports, {
            "version": 1, "workspace": locator["workspace"], "node": locator["node_id"],
            "scenario": locator["scenario_id"], "revision": locator["spec_sha256"],
            "binding": "selection-binding", "criterion": names["criterion"],
            "element": names["element"], "requires": ["roads.read"],
        })
        names["native"] = {"profile": "bdd_scenarios_v1", "capabilitiesDigest": digest(ports)}
        write(mapping, names)

    pin(native)
    subprocess.run(command, check=True)
    subprocess.run([command[0], "verify-native", *command[2:]], check=True)
    expected = catalog.read_bytes()
    source = directory / "Projection.swift"
    subprocess.run([command[0], "emit-swift", catalog, source], check=True)
    consumer = directory / "Client.swift"
    consumer.write_text("""
public protocol RoadReading: Sendable { func isOpen() -> Bool }
func use(_ deps: RouteSpec.SelectionDependencies) -> Bool { deps.roads.isOpen() }
""")
    compiler = ["swiftc", "-typecheck", "-swift-version", "6", "-I", tools, "-I", tools / "Modules", source, consumer]
    subprocess.run(compiler, check=True)
    consumer.write_text(consumer.read_text().replace("deps.roads.isOpen()", "deps.roads.close()"))
    expect_failure(compiler, "has no member 'close'")
    expect_failure(legacy, "mapping for the selected catalog mode")
    ports.write_bytes(ports.read_bytes() + b" ")
    expect_failure(command, "pinned capabilities digest")
    pin(original)
    expect_failure(command, "unsupported_field")
    for bad, reason in [
        (native.replace("      steps:", "      requires: null\n      steps:"), "unsupported_field"),
        (native.replace("      steps:", "      extra: true\n      steps:"), "unsupported_field"),
        (native.replace("      steps:", "      steps: []\n      steps:"), "duplicate_yaml_key"),
        (native.replace("When the selector runs", "false"), "invalid_value"),
    ]:
        pin(bad)
        expect_failure(command, reason)
    if catalog.read_bytes() != expected:
        raise RuntimeError("A rejected projection replaced the last valid catalog")
    pin(native)
    ports.unlink()
    status = subprocess.run(command, capture_output=True)
    if status.returncode == 0 or catalog.read_bytes() != expected:
        raise RuntimeError("Missing capability source must prevent regeneration")
    print("Native BDD and Swift port passed. Mixed, missing, stale and malformed inputs rejected.")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Usage: check-native-bdd.py SWIFT_BIN_DIRECTORY SPECGRAPH_CHECKOUT")
    with tempfile.TemporaryDirectory(prefix="speclink-native-") as scratch:
        check(Path(scratch), Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
