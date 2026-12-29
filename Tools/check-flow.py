"""Check catalog-only Route and source-indexed BoundDispatch flows with their explicit controls."""

import argparse
import hashlib
import json
from pathlib import Path
import runpy
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
FIXTURE = Path("Examples/RouteObservation")


def check(work, cache, scratch):
    app = work / FIXTURE
    source = app / "Sources/RouteObservation"
    work.mkdir(parents=True, exist_ok=True)
    (work / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    shutil.copytree(ROOT / FIXTURE, app)
    shutil.copyfile(ROOT / "Developer/Package.resolved", app / "Package.resolved")
    mapping = json.loads((app / "mapping.json").read_bytes())
    # This demo uses the local Route.swift content hash as its fixture revision.
    if hashlib.sha1((source / "Route.swift").read_bytes()).hexdigest() != mapping["client"]["revision"]:
        raise ValueError("Route.swift differs from the local fixture revision")

    # Use one client build graph for both products, including the pinned Git runtime.
    swift = ["swift", "build", "--scratch-path", scratch, "--cache-path", cache,
             "--force-resolved-versions", "--disable-experimental-prebuilts", "-j", "4"]
    binary = Path(subprocess.check_output([*swift, "--show-bin-path"], cwd=app, text=True).strip())

    def run(*args):
        subprocess.run(args, cwd=app, check=True)

    run(*swift, "--product", "spec-catalog")
    tool = binary / "spec-catalog"
    run(tool, "generate-local", "passport.json", "plan.json", "mapping.json", "Catalog.json")
    run(tool, "emit-swift", "Catalog.json", source / "Catalog.generated.swift")
    # Compile a real older binding against the current catalog, then regenerate the adapter.
    mapping["site"]["name"] = "previousSelection"
    (app / "changed.json").write_text(json.dumps(mapping))
    run(tool, "generate-local", "passport.json", "plan.json", "changed.json", "ChangedCatalog.json")
    run(tool, "emit-flow", "ChangedCatalog.json", "changed.json", source / "Adapter.generated.swift")
    run(*swift, "--product", "RouteObservation")
    run(binary / "RouteObservation", "--expect-stale")
    run(tool, "emit-flow", "Catalog.json", "mapping.json", source / "Adapter.generated.swift")
    run(*swift, "--product", "RouteObservation")
    executable = binary / "RouteObservation"
    run(executable, app, "sha256:" + hashlib.sha256(executable.read_bytes()).hexdigest())

    trial = runpy.run_path(str(ROOT / "Examples/BoundDispatch/trial.py"))
    trial["check"](work, swift, binary)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path, help="fresh directory for the trial and local reports")
    parser.add_argument("--cache-path", type=Path, help="shared SwiftPM cache")
    parser.add_argument("--scratch-path", type=Path, help="isolated SwiftPM build directory")
    args = parser.parse_args()
    check(args.work.resolve(), (args.cache_path or args.work / "cache").resolve(),
          (args.scratch_path or args.work / "swiftpm").resolve())
