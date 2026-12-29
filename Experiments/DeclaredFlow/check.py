"""Run the attached-declaration variants against the same questions as the source-indexed and expression clients."""

import argparse
import json
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import uuid
import xml.etree.ElementTree as XML

from declared import compiler, inspect, require

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
PREVIOUS = ROOT / "Experiments/ObservedFlow"
sys.path.insert(0, str(PREVIOUS))
REFERENCE = runpy.run_path(str(PREVIOUS / "check.py"))
sys.path.pop(0)
require(REFERENCE["inspect"].__module__ == "resolved" and inspect.__module__ == "declared",
        "Wrong compiler checks imported")
CLIENT, BASE = REFERENCE["CLIENT"], REFERENCE["BASE"]
read, write, digest = (BASE[k] for k in ("read", "write", "digest"))


def stage(directory, omit=(), scope=False, override=None):
    tree = directory / "stage"
    fixture = tree / CLIENT
    shutil.copytree(ROOT / CLIENT, fixture, ignore=shutil.ignore_patterns(".*", "__pycache__"))
    shutil.copy(HERE / "Package.swift", fixture)
    shutil.copytree(HERE / "Sources", fixture / "Sources", dirs_exist_ok=True)
    shutil.copy(PREVIOUS / "Sources/ParcelKit/Observation.swift", fixture / "Sources/ParcelKit")
    subprocess.run(["patch", "-p1", "-i", HERE / "fixture.patch"], cwd=fixture, check=True)
    (tree / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    (tree / "Examples/Dispatch").symlink_to(ROOT / "Examples/Dispatch", target_is_directory=True)
    production = fixture / "Sources/ParcelKit"
    label = production / "Label.swift"
    for role in omit:
        file = production / "Dispatch.swift" if role == "DeclaredObject" else label
        before = file.read_text().splitlines(keepends=True)
        after = [row for row in before if not row.startswith("@" + role + "(")]
        require(len(before) == len(after) + 1, "Expected one declaration of " + role)
        file.write_text("".join(after))
    if scope:
        label.write_text(label.read_text().replace("@Implements(", "@SpecScope("))
    if override:
        override(fixture)

    # Source identity is calculated *after* changing the client, before the catalog and its dependent roles.
    variant = directory / "macro"
    variant.mkdir()
    (variant / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    app = variant / CLIENT
    runpy.run_path(str(fixture / "trial.py"))["prepare"](app)
    return app


def call(app, *cmd):
    subprocess.run(cmd, cwd=app, check=True)


def reject(app, reason, *cmd):
    proc = subprocess.run(cmd, cwd=app, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    messages = [line for line in proc.stdout.splitlines() if ": error:" in line or line.startswith("spec-index:")]
    require(proc.returncode and reason in proc.stdout,
            f"Expected {reason}\n" + ("\n".join(messages[:6]) or proc.stdout[-850:]))
    print("Rejected", reason, flush=True)


def project(app, binary):
    tool = binary / "spec-catalog"
    call(app, tool, "generate-local", "passport.json", "plan.json", "mapping.json", "Catalog.json")
    call(app, tool, "emit-swift", "Catalog.json", "Sources/ParcelKit/Catalog.generated.swift")
    for pin in ("Catalog.json", "mapping.json"):
        shutil.copy(app / pin, app / "Sources/PinnedFlow" / pin)
    return read(app / "Catalog.json")


def unchanged(app):
    for pin in ("Catalog.json", "mapping.json"):
        require(digest(app / pin) == digest(app / "Sources/PinnedFlow" / pin), f"Detached macro input: {pin}")
    for path, expected in read(app / "source-lock.json")["files"].items():
        require(digest(app / path) == expected, f"Changed source: {path}")



def selected_tests(app, swift, binary):
    operations = app / "operations"
    index = binary / "spec-index"
    describe = ["swift", "package", *swift[2:], "describe", "--type", "json"]
    snapshot = [index, "--client-snapshot", app, "package.json", "Catalog.json"]
    for case, target in [("bound", "printsExpress"), ("filtered", "standardOrder")]:
        folder = operations / case
        folder.mkdir()
        before, results = folder / "snapshot.json", folder / "tests.xml"
        (app / "package.json").write_bytes(subprocess.check_output(describe, cwd=app))
        before.write_bytes(subprocess.check_output(snapshot, cwd=app))
        call(app, "swift", "test", *swift[2:], "--disable-xctest", "--filter", target, "--xunit-output", results)
        (app / "package.json").write_bytes(subprocess.check_output(describe, cwd=app))
        command = [index, "--client-report", app, "package.json", "Catalog.json", before, results]
        (folder / "report.json").write_bytes(subprocess.check_output(command, cwd=app))


def run_variant(folder, swift, binary, omit=(), scope=False):
    print("Testing", folder.name, flush=True)
    app = stage(folder, omit, scope)
    contract = project(app, binary)
    unchanged(app)
    call(app, *swift, "--product", "ParcelReview")
    call(app, *swift, "--product", "ParcelKit")
    describe = ["swift", "package", *swift[2:], "describe", "--type", "json"]
    (app / "package.json").write_bytes(subprocess.check_output(describe, cwd=app))
    index = binary / "spec-index"
    emit = [index, "--emit-flow", app, "package.json", "Catalog.json", "mapping.json", folder / "Reference.swift"]
    if all(name in omit for name in ("Consumes", "Produces")):
        call(app, *emit)
    else:
        reject(app, "visible synchronous unary function", *emit)
    require(not (app / "Sources/ParcelKit/Flow.generated.swift").exists(), "Unexpected generated flow")
    cli = compiler(app, binary, folder / "module-cache")
    inspect(app, cli, contract, folder)
    ops = app / "operations"
    ops.mkdir()
    # Index and test the actual declarations, including the attributes. The staging test in #56
    # also moves free functions and would split an attached attribute from its declaration here.
    selected_tests(app, swift, binary)
    direct = folder / "ParcelKit"
    shutil.copy2(binary / "ParcelKit", direct)
    BASE["exercise"](app, binary)
    BASE["check_test_reports"](ops)
    require(digest(direct) == digest(binary / "ParcelKit"), "Producer changed during replay")
    unchanged(app)
    return app


def check(work, scratch, cache):
    swift = ["swift", "build", "--scratch-path", scratch, "--cache-path", cache,
             "--disable-experimental-prebuilts", "--force-resolved-versions", "-j", "4"]
    reference = work / "reference"
    reference.mkdir()
    REFERENCE["check"](reference, scratch, cache)
    return variants(work, swift, reference)


def variants(work, swift, reference):
    tool = reference / "baseline/Examples/RouteObservation"
    binary = Path(subprocess.check_output([*swift, "--show-bin-path"], cwd=tool, text=True).strip())
    both = ("Consumes", "Produces")
    forms = {"full": (), "without-consumer": both[:1], "without-output": both[1:], "lean": both, "scope": both}
    reports = {}
    for name, omissions in forms.items():
        folder = work / name
        app = run_variant(folder, swift, binary, omissions, name == "scope")
        (folder / "baseline").symlink_to(reference / "baseline", target_is_directory=True)
        REFERENCE["compare"](folder)
        ops = app / "operations"
        links = read(ops / "bound/snapshot.json")["links"]
        reports[name] = {"links": [link["kind"] for link in links],
                         "catalog": digest(app / "Catalog.json"),
                         "revision": read(app / "source-lock.json")["revision"],
                         "bound": read(ops / "bound/report.json")["findings"][0]["status"],
                         "filtered": read(ops / "filtered/report.json")["findings"][0]["status"]}
        write(work / (name + ".json"), reports[name])
    require(len({row["revision"] for row in reports.values()}) == len(forms), "Reused staged inputs")
    write(work / "annotations.json", reports)
    controls(work, swift, binary, both)
    exclusions(work, swift, binary, both)
    print("Verified full, individual omissions, lean and scoped clients plus all controls", flush=True)


def exclusions(work, swift, binary, both):
    # These stages have fresh packages and independent local revisions before the missing link is tested.
    for marker in ("Implements", "DeclaredObject", "Verifies"):
        folder = work / ("absent-" + marker)
        def unbind(fixture):
            tests = fixture / "Tests/ParcelChecks/LabelTests.swift"
            tests.write_text(tests.read_text().replace("@Test(.verifies(DispatchSpec.priorityMark))", "@Test"))

        app = stage(folder, both if marker == "Verifies" else (*both, marker),
                    override=unbind if marker == "Verifies" else None)
        contract = project(app, binary)
        unchanged(app)
        if marker == "DeclaredObject":
            # A normal incremental build can stop after the first missing declaration.
            cli = compiler(app, binary, folder / "modules")
            probe = subprocess.run([*cli, "-typecheck", "-whole-module-optimization"], cwd=app,
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            errors = [line for line in probe.stdout.splitlines() if ": error:" in line]
            for file, symbol in (("Label.swift", "templates"), ("Run.swift", "dispatch")):
                wanted = f"cannot find '{symbol}' in scope"
                require(probe.returncode and any(file + ":" in line and wanted in line for line in errors),
                        f"Expected {file} {wanted} in {errors[:5]}")
                print("Verified", file, wanted, flush=True)
            continue

        call(app, *swift, "--product", "ParcelKit")
        cli = compiler(app, binary, folder / "cache")
        inspect(app, cli, contract, folder)
        ops = app / "operations"
        ops.mkdir()
        if marker == "Implements":
            describe = ["swift", "package", *swift[2:], "describe", "--type", "json"]
            (app / "package.json").write_bytes(subprocess.check_output(describe, cwd=app))
            reject(app, "Expected one linked decision site", binary / "spec-index",
                   "--client-snapshot", app, "package.json", "Catalog.json")
        else:
            selected_tests(app, swift, binary)
            report = read(ops / "bound/report.json")
            require(report["findings"][0]["status"] == "missing_binding", "A bare @Test gained a criterion")
            suite = XML.parse(ops / "bound/tests.xml")
            tests = suite.findall(".//testcase")
            require(len(tests) == 1 and tests[0].get("classname") == "ParcelChecks"
                    and tests[0].get("name") == "printsExpress()"
                    and all(not suite.findall(".//" + tag) for tag in ("skipped", "failure", "error")),
                    "Expected the unlinked test to run successfully")
            print("Unlinked test", report["findings"], flush=True)
        BASE["exercise"](app, binary)
        unchanged(app)
        print(marker, "compiled and ran nine operations; an evidence link is missing", flush=True)


def controls(work, swift, binary, both):
    folder = work / "lean"
    app = folder / "macro" / CLIENT
    tag = app / "Sources/ParcelKit/Label.swift"
    program = app / "Sources/DeclarationMacros/Owner.swift"
    index, producer = binary / "spec-index", binary / "ParcelKit"
    frozen = folder / "ParcelKit"
    # Each variant embeds its own contract. Never reuse the plugin built for the previous variant.
    call(app, *swift, "--product", "ParcelKit")
    unchanged(app)
    cli = compiler(app, binary, folder / "modules")
    catalog = read(app / "Catalog.json")
    mapping = read(app / "mapping.json")
    ordinary, source = program.read_bytes(), tag.read_bytes()

    def audit(name, diagnosis="Resolved roles differ"):
        try:
            inspect(app, cli, catalog, None)
        except ValueError as fault:
            require(name in str(fault) and diagnosis in str(fault), f"Unexpected rejection: {fault}")
            print("Rejected typed substitution", name, flush=True)
            return
        raise ValueError("Accepted " + name)

    def substitute(before, after):
        require(ordinary.count(before) == 1, "Moved substitution point")
        program.write_bytes(ordinary.replace(before, after))
        call(app, *swift, "--product", "ParcelKit")

    inspect(app, cli, catalog, None)
    probes = HERE / "Controls.swift"
    for flag, reason in (
        ("SDK_OWNER", "no member 'templates'"), ("FOREIGN", "no member 'transport'"),
        ("WRITE", "no member 'write'"), ("LEAK", "no member 'templates'"),
        ("INPUT", "no member 'templates'"), ("NONREADER", "missing argument"), ("BAD_OWNER", "does not conform")
    ):
        reject(app, reason, *cli, "-D", flag, probes, "-typecheck")
    try:
        marker = "@Produces(DispatchSpec.outputRole)\n"
        labeled = work / "full/macro" / CLIENT / "Sources/ParcelKit/Label.swift"
        origin = labeled.read_text()
        require(origin.count(marker) == 1, "Missing output marker")
        shifted = origin.replace(marker, "").replace("func renderLabel", marker + "func renderLabel")
        tag.write_text(shifted)
        reject(app, "Expected printMark for outputRole", *cli, "-typecheck")
        tag.write_bytes(source + (HERE / "Other.swift").read_bytes())
        substitute(br"consumer: \(raw: roles.consumer.anchor.symbol)", b"consumer: otherRenderer")
        audit("otherRenderer")
        substitute(b"flow.consumer($0)", b"otherRenderer($0)")
        audit("otherRenderer", "Unexpected invocation")
        tag.write_bytes(source)
        substitute(br"input: \\.\(raw: binding.inputMember)", br"input: \\.displayed")
        audit("displayed")
        program.write_bytes(ordinary)
        call(app, *swift, "--product", "ParcelKit")
        inspect(app, cli, catalog, None)

        # A read in the same method is insufficient when the helper receives another reader.
        tag.write_bytes(source.replace(b"using: templates)", b"using: OtherTemplates())")
                        .replace(b"let template = try loadTemplate", b"_ = templates\n        let template = try loadTemplate")
                        + (HERE / "Reader.swift").read_bytes())
        audit("binding port", "Unresolved")

        # Change a method's codomain, retaining a valid method body.
        tag.write_bytes(source.replace(b"throws -> PrintJob", b"throws -> Template")
                        .replace(b"return PrintJob(actual: template.substitute ?? chosen, templateOverride: template.override)",
                                 b"return template"))
        reject(app, "cannot convert", *cli, "-typecheck")
    finally:
        program.write_bytes(ordinary)
        tag.write_bytes(source)
    unchanged(app)

    def question(area, origin, product):
        case = area / "masked"
        (case / "events").mkdir(parents=True)
        write(case / "request.json", BASE["request"](str(uuid.uuid4()).upper(), digest(product), origin))
        shutil.copy(app / "operations/masked/order.json", case)
        (area / "inputs").mkdir()
        shutil.copy(origin / "Catalog.json", area)
        shutil.copy(origin / "mapping.json", area / "inputs")
        return case

    for kind, reason in (("mapping", "staleMapping"), ("catalog", "staleCatalog")):
        area = work / ("drift-" + kind)
        case = question(area, app, frozen)
        data = area / ("Catalog.json" if kind == "catalog" else "inputs/mapping.json")
        with data.open("ab") as stream:
            stream.write(b" ")
        reject(app, reason, frozen, "masked", case)
        require(not list((case / "events").iterdir()) and not (case / "effects.json").exists(), "Unexpected delivery")

    def changed(fixture):
        path = fixture / "binding.json"
        binding = read(path)
        binding["inputMember"] = "displayed"
        path.write_text(json.dumps(binding, indent=2) + "\n")

    # Both inputs must be refreshed. Address a different member with a fresh local revision.
    for name, omitted in [("disagree", ()), ("projection-control", both)]:
        area = work / name
        client = stage(area, omitted, override=changed)
        fresh = project(client, binary)
        unchanged(client)
        if name == "disagree":
            reject(client, "Consumer member differs from pinned displayed", *swift, "--product", "ParcelKit")
            continue
        call(client, *swift, "--product", "ParcelKit")
        inspect(client, compiler(client, binary, area / "modules"), fresh, area)
        case = question(area, client, producer)
        reject(client, "invalidProjection", producer, "masked", case)
        require([p.name for p in (case / "events").iterdir()] == ["event-1.json"]
                and not (case / "effects.json").exists(), "Unexpected projection evidence")
        unchanged(client)

    # The mismatch between the old catalog and the new mapping must fail before any new client command.
    describe = ["swift", "package", *swift[2:], "describe", "--type", "json"]
    (app / "package.json").write_bytes(subprocess.check_output(describe, cwd=app))
    reject(app, "mapping digest mismatch", index, "--emit-flow", app, "package.json", "Catalog.json",
           client / "mapping.json", work / "Stale.swift")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path, help="new work directory outside the repository")
    parser.add_argument("--scratch-path", type=Path, help="fresh, experiment-only SwiftPM scratch directory")
    parser.add_argument("--cache-path", type=Path, help="SwiftPM dependency cache")
    config = parser.parse_args()
    work = config.work.resolve()
    scratch = (config.scratch_path or work / "scratch").resolve()
    cache = (config.cache_path or work / "cache").resolve()
    require(not any(p.is_relative_to(ROOT) for p in (work, scratch, cache)), "Choose paths outside the checkout")
    require(not work.exists() and not scratch.exists(), "Use fresh work and scratch paths")
    work.mkdir(parents=True)
    check(work, scratch, cache)
