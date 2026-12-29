"""Shared local SwiftPM tools and compiler options for the flow fixtures."""

import json
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def flags(scratch, cache):
    return ["--scratch-path", scratch, "--cache-path", cache, "--disable-experimental-prebuilts",
            "--force-resolved-versions", "--disable-build-manifest-caching", "-j", "4"]


def call(app, *command):
    subprocess.run(command, cwd=app, check=True)


def reject(app, reason, *command):
    probe = subprocess.run(command, cwd=app, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    require(probe.returncode and reason in probe.stdout, f"Expected {reason}\n{probe.stdout[-1500:]}")
    print("Rejected", reason, flush=True)


def describe(app, swift):
    command = ["swift", "package", *swift[2:], "describe", "--type", "json"]
    (app / "package.json").write_bytes(subprocess.check_output(command, cwd=app))


def build_tools(work, swift):
    tools = work / "tools"
    tools.mkdir(parents=True)
    (tools / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    package = tools / "Examples/RouteObservation"
    package.mkdir(parents=True)
    shutil.copy(ROOT / "Examples/RouteObservation/Package.swift", package)
    shutil.copytree(ROOT / "Examples/RouteObservation/Sources", package / "Sources")
    shutil.copy(ROOT / "Developer/Package.resolved", package)
    for product in ("spec-catalog", "spec-index"):
        call(package, *swift, "--product", product)
    return Path(subprocess.check_output([*swift, "--show-bin-path"], cwd=package, text=True).strip())


def compiler(app, binary, cache, *plugins):
    target = json.loads(subprocess.check_output(["swiftc", "-print-target-info"]))["target"]["unversionedTriple"]
    cmd = ["swiftc", "-parse-as-library", "-swift-version", "6", "-module-name", "ParcelKit",
           "-D", "DEBUG", "-D", "SWIFT_PACKAGE",
           "-target", target.replace("macosx", "macosx15.0"), "-I", binary, "-F", binary / "PackageFrameworks",
           "-module-cache-path", cache]
    for name in ("SpecLinkMacros", *plugins):
        cmd.extend(["-load-plugin-executable", f"{binary / name}#{name}"])
    return [*cmd, *sorted((app / "Sources/ParcelKit").glob("*.swift"))]
