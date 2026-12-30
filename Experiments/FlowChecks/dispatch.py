"""Stage and test disposable BoundDispatch clients, including attached declarations."""

import shutil
import subprocess
from pathlib import Path

from Examples.BoundDispatch import trial

from .harness import ROOT, call, describe

CLIENT = Path("Examples/BoundDispatch")
SOURCE = Path("Sources/ParcelKit")
FLOW = SOURCE / "Flow.generated.swift"


def stage(folder, variant, *, macro=False):
    tree = folder / "stage"
    fixture = tree / CLIENT
    shutil.copytree(ROOT / CLIENT, fixture, ignore=shutil.ignore_patterns(".*", "__pycache__"))
    shutil.copytree(variant / "Sources", fixture / "Sources", dirs_exist_ok=True)
    if macro:
        shutil.copy(variant / "Package.swift", fixture)
        shutil.copy(Path(__file__).parent / "MacroSupport/Observation.swift", fixture / "Sources/ParcelKit")
    else:
        shutil.copy(variant / "binding.json", fixture)
    call(fixture, "patch", "-p1", "-i", variant / "fixture.patch")
    return fixture


def prepare(folder, fixture):
    client = folder / "client"
    client.mkdir()
    (client / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    app = client / CLIENT
    trial.prepare(app, fixture)
    return app


def project(app, binary):
    tool = binary / "spec-catalog"
    call(app, tool, "generate-local", "passport.json", "plan.json", "mapping.json", "Catalog.json")
    call(app, tool, "emit-swift", "Catalog.json", SOURCE / "Catalog.generated.swift")


def selected_tests(app, swift, binary):
    operations = app / "operations"
    index = binary / "spec-index"
    snapshot = [index, "--client-snapshot", app, "package.json", "Catalog.json"]
    for case, target in [("bound", "printsExpress"), ("filtered", "standardOrder")]:
        folder = operations / case
        folder.mkdir()
        before, results = folder / "snapshot.json", folder / "tests.xml"
        describe(app, swift)
        before.write_bytes(subprocess.check_output(snapshot, cwd=app))
        call(app, "swift", "test", *swift[2:], "--disable-xctest", "--filter", target, "--xunit-output", results)
        describe(app, swift)
        command = [index, "--client-report", app, "package.json", "Catalog.json", before, results]
        (folder / "report.json").write_bytes(subprocess.check_output(command, cwd=app))


def exercise(app, swift, binary):
    (app / "operations").mkdir()
    selected_tests(app, swift, binary)
    capture(app, binary)


def capture(app, binary):
    # SwiftPM replaces the producer between packages and again during negative controls.
    output = app.parents[1]
    if output.name == "client":
        output = output.parent
    frozen = output / "ParcelKit"
    shutil.copy2(binary / "ParcelKit", frozen)
    for module in ("ParcelKit", "SpecLink", "SpecLinkRuntime"):
        source = binary / (module + ".swiftmodule")
        if not source.exists():
            source = binary / "Modules" / source.name
        target = output / source.name
        if source.is_dir():
            shutil.copytree(source, target)
        else:
            shutil.copy2(source, target)
    trial.exercise(app, binary)
    trial.check_test_reports(app / "operations")
    trial.require(trial.digest(frozen) == trial.digest(binary / "ParcelKit"), "Changed producer during exercise")
