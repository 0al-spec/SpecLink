"""Build three independent Route consumers and retain local M1 observations."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from time import monotonic
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
TRIAL = ROOT / "Examples/MacroTrial"
ROUTE = ROOT / "Examples/Route"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read(path):
    return json.loads(path.read_bytes())


def save(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n")


def run(*args, cwd):
    cwd = cwd.resolve()
    result = subprocess.run(args, cwd=cwd, stdout=subprocess.PIPE,
                            env=dict(os.environ, SPECLINK_M1_CLIENT=str(cwd)))
    if result.returncode:
        sys.stderr.buffer.write(result.stdout)
        result.check_returncode()
    return result.stdout


def swift(package, action, *args):
    # Replan for each package root while retaining dependency builds for this trial only.
    build = package.parents[1] / "build"
    return run(
        "swift",
        action,
        "--scratch-path",
        build,
        "--cache-path",
        CACHE,
        "--force-resolved-versions",
        "--disable-experimental-prebuilts",
        "--disable-build-manifest-caching",
        "-j",
        "4",
        *args,
        cwd=package,
    )


def binaries(package):
    return Path(swift(package, "build", "--show-bin-path").decode().strip())


def install(work):
    kit = work / "Toolchain"
    for name in ("Sources", "Plugins"):
        shutil.copytree(ROOT / name, kit / name)
    dev = kit / "Developer"
    dev.mkdir()
    for name in ("Sources", "Plugins"):
        (dev / name).symlink_to("../" + name, target_is_directory=True)
    for name in ("Package.swift", "Package.resolved"):
        shutil.copyfile(ROOT / "Developer" / name, dev / name)
    shutil.copytree(ROOT / "Developer/Tests", dev / "Tests")
    swift(dev, "build")
    return binaries(dev)


def prepare(folder, style, tools):
    # Sibling package roots keep the Swift compiler's working directory stable.
    package = folder.parent / "Toolchain" / style
    shutil.copytree(TRIAL, package)
    folder.mkdir()
    app = folder / "Client"
    app.symlink_to("../Toolchain/" + style, target_is_directory=True)
    (app / "Toolchain").mkdir()
    (app / "Toolchain/Developer").symlink_to("../../Developer", target_is_directory=True)
    shutil.copyfile(ROOT / "Developer/Package.resolved", app / "Package.resolved")
    source = app / "Sources/RouteExample/RouteExample.swift"
    passport = read(ROUTE / "passport.json")
    elements = {item["id"]: item for item in passport["spec"]["implementation"]["elements"]}
    elements["route-check"]["anchors"][0]["path"] = "Sources/RouteExample/Roads.swift"
    if style == "SpecObject":
        shutil.copyfile(app / "Object.swift", source)
    else:
        source.write_text((app / "Function.swift").read_text().replace("@Implements", "@" + style))
        elements["candidate-selection"]["anchors"][0]["symbol"] = "selectRoute"
    save(app / "passport.json", passport)
    inputs = (ROUTE / "Workspace", "passport.json", ROUTE / "mapping.json", "Catalog.json")
    run(tools / "spec-catalog", "generate", *inputs, cwd=app)
    swift(app, "build")
    run(tools / "spec-catalog", "verify", *inputs, cwd=app)
    require(
        read(app / "Package.resolved")["pins"] == read(ROOT / "Developer/Package.resolved")["pins"],
        "Tool and consumer dependency revisions differ",
    )
    (folder / "package.json").write_bytes(swift(app, "package", "describe", "--type", "json"))
    return app


def passing_tests(xml, filtered):
    cases = list(ET.parse(xml).iter("testcase"))
    selected = sorted((case.attrib["classname"], case.attrib["name"]) for case in cases)
    expected = ["closedRoad()"] if filtered else ["closedRoad()", "picksFirstAvailable()"]
    require(
        selected == [("RouteTests", name) for name in expected]
        and all(case.find(tag) is None for case in cases for tag in ("skipped", "failure", "error")),
        f"Expected passing RouteTests cases {expected}: {xml}",
    )
    return [name for _, name in selected]


def attempt(app, tools, selection, expected_hits):
    folder = app.parent / selection
    folder.mkdir()
    xml = folder / "tests.xml"
    flags = ["--filter", "closedRoad"] if selection == "filtered" else []
    log = swift(app, "test", "--disable-xctest", "--xunit-output", xml, *flags)
    (folder / "tests.log").write_bytes(log)
    tests = passing_tests(xml, bool(flags))

    # The application is a separate process, including when the bound test was filtered out.
    output = run(binaries(app) / "RouteDemo", cwd=app)
    (folder / "demo.log").write_bytes(output)
    first, *hits = output.splitlines(keepends=True)
    operation, route = first.decode().split()
    require(route == "coast" and len(hits) == expected_hits, f"Unexpected invocation: {output!r}")
    entries = folder / "entries.jsonl"
    entries.write_bytes(b"".join(hits))
    args = [
        tools / "spec-index",
        "--root",
        app.resolve(),
        "--xunit",
        xml,
        "--entries",
        entries,
        "--package-description",
        app.parent / "package.json",
    ]
    report = folder / "report.json"
    report.write_bytes(run(*args, "Catalog.json", cwd=app))
    data = read(report)
    (implementation,) = [link for link in data["links"] if link["kind"] in ("implements", "scope")]
    (verification,) = [link for link in data["links"] if link["kind"] == "verifies"]
    (finding,) = [item for item in data["findings"] if item["obligation"] == verification["reference"]]
    elements = read(app / "passport.json")["spec"]["implementation"]["elements"]
    (anchor,) = next(item["anchors"] for item in elements if item["id"] == "candidate-selection")
    unbound = sorted((item["obligation"], item["status"]) for item in data["findings"] if item != finding)
    symbol = "RouteSelector.callAsFunction" if app.parent.name == "SpecObject" else "selectRoute"
    require(
        data["admission"] == "not_evaluated"
        and data["identity"]["binding"] == "selection-binding"
        and implementation["kind"] == ("scope" if expected_hits else "implements")
        and implementation["code"] == 17
        and data["identity"]["anchor"] == anchor
        and implementation["path"] == anchor["path"]
        and implementation["symbol"] == anchor["symbol"] == symbol
        and implementation["reference"] == "RouteSpec.selection"
        and verification["reference"] == "RouteSpec.firstAvailable"
        and finding["criterion"] == "deterministic-selection"
        and finding["test"] == "RouteTests.picksFirstAvailable()"
        and finding["status"] == ("no_result" if flags else "passed")
        and unbound
        == [("RouteSpec.noPath", "missing_binding"), ("RouteSpec.unchangedWorld", "missing_binding")],
        f"Unexpected binding or finding: {report}",
    )
    require(
        len(data["entries"]) == expected_hits
        and all(
            hit["operation"] == int(operation)
            and hit["site"] == implementation["code"]
            and hit["reference"] == implementation["reference"]
            and hit["criteria"] == [finding["criterion"]]
            for hit in data["entries"]
        ),
        f"Unexpected operation or site: {report}",
    )
    return {
        "selection": selection,
        "tests": tests,
        "finding": finding,
        "operation": int(operation),
        "route": route,
        "entries": data["entries"],
    }, data


def reject_foreign(app, tools, identity):
    # Keep the same site, Swift symbol, coordinates and passport. Change only an obligation code.
    other = read(ROUTE / "mapping.json")
    other["obligations"][0]["code"] = 34
    save(app / "foreign-mapping.json", other)
    run(
        tools / "spec-catalog",
        "generate",
        ROUTE / "Workspace",
        "passport.json",
        "foreign-mapping.json",
        "Foreign.json",
        cwd=app,
    )
    foreign = app / "Foreign.json"
    digest = "sha256:" + hashlib.sha256(foreign.read_bytes()).hexdigest()
    require(
        read(foreign)["sites"] == read(app / "Catalog.json")["sites"] and identity["catalogDigest"] != digest,
        "Expected a different catalog with the same site",
    )
    full = app.parent / "full"
    result = subprocess.run(
        [
            tools / "spec-index",
            "--root",
            app.resolve(),
            "--xunit",
            full / "tests.xml",
            "--entries",
            full / "entries.jsonl",
            "--package-description",
            app.parent / "package.json",
            foreign,
        ],
        cwd=app,
        capture_output=True,
    )
    (full / "foreign.stderr").write_bytes(result.stderr)
    require(
        result.returncode == 1
        and not result.stdout
        and b"entry.catalogDigest missing or stale" in result.stderr,
        f"Expected catalog rejection: {result.stderr!r}",
    )
    return {"catalogDigest": digest, "site": other["site"]["code"], "reason": result.stderr.decode().strip()}


def trial(work):
    start = monotonic()
    tools = install(work)
    print(f"Developer tools: {monotonic() - start:.1f}s", flush=True)
    result = {"swift": run("swift", "--version", cwd=work).decode().strip(), "variants": {}}
    for style, hits in (("Implements", 0), ("SpecScope", 1), ("SpecObject", 1)):
        print(f"Building @{style}", flush=True)
        start = monotonic()
        app = prepare(work / style, style, tools)
        full, report = attempt(app, tools, "full", hits)
        filtered, second = attempt(app, tools, "filtered", hits)
        require(
            report["links"] == second["links"]
            and report["identity"] == second["identity"]
            and full["operation"] != filtered["operation"],
            "Expected stable bindings across distinct runs",
        )
        variant = {
            "identity": report["identity"],
            "links": report["links"],
            "admission": report["admission"],
            "attempts": [full, filtered],
        }
        if hits:
            variant["foreign"] = reject_foreign(app, tools, report["identity"])
        result["variants"][style] = variant
        print(f"@{style} build and checks: {monotonic() - start:.1f}s", flush=True)
    save(work / "report.json", result)
    print(work / "report.json")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--cache-path", type=Path)
    args = parser.parse_args()
    destination = args.destination.resolve()
    require(not destination.is_relative_to(ROOT), "Choose a fresh directory outside the checkout")
    destination.mkdir(mode=0o700)
    CACHE = (args.cache_path or destination / "cache").resolve()
    (destination / "tmp").mkdir()
    os.environ.update(
        TMPDIR=str(destination / "tmp"),
        GIT_TERMINAL_PROMPT="0",
        CLANG_MODULE_CACHE_PATH=str(destination / "clang"),
        SWIFT_MODULECACHE_PATH=str(destination / "modules"),
    )
    trial(destination)
