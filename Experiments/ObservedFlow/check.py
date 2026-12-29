"""Build the expression macro comparison with only its own plugin and the SDK."""

import json
import shutil
import uuid
from functools import partial
from pathlib import Path

from Examples.BoundDispatch.trial import check_anchors, digest, read, request, write

from ..FlowChecks import dispatch
from ..FlowChecks.harness import call, describe, require
from ..FlowChecks.harness import compiler as client_compiler
from ..FlowChecks.harness import reject as refuse
from ..FlowChecks.macro import inspect as inspect_expansion

HERE = Path(__file__).resolve().parent


def compiler(app, binary, cache):
    return client_compiler(app, binary, cache, "ObservationMacros")


def inspect(app, cli, contract, evidence, mapping=None):
    inspect_expansion(app, cli, contract, evidence, mapping, attached=False)


def check(work, swift, binary, matrix):
    app = dispatch.prepare(work, dispatch.stage(work, HERE, macro=True))
    source = app / "Sources/ParcelKit"

    run = partial(call, app)
    reject = partial(refuse, app)
    dispatch.project(app, binary)
    run(*swift, "--product", "ParcelReview")
    run(*swift, "--product", "ParcelKit")
    require(not (source / "Flow.generated.swift").exists(), "Unexpected adapter in macro target")
    cli = compiler(app, binary, work / "modules")
    describe(app, swift)
    # The indexer checks declarations, target and binding. Its reference is outside all Swift targets.
    emit = [binary / "spec-index", "--emit-flow", app, "package.json", "Catalog.json", "mapping.json",
            work / "Reference.swift"]
    run(*emit)
    contract = read(app / "Catalog.json")
    inspect(app, cli, contract, work)

    def checked_sources():
        for name, expected in read(app / "source-lock.json")["files"].items():
            require(digest(app / name) == expected, f"Changed source: {name}")

    checked_sources()

    operations = app / "operations"
    operations.mkdir()
    check_anchors(app, swift, binary, reject)
    dispatch.capture(app, binary)
    matrix.record("observed", app)
    controls(app, swift, binary, cli, contract, emit, run, reject)
    inspect(app, cli, contract, None)
    checked_sources()


def controls(app, swift, binary, cli, contract, emit, run, reject):
    source = app / "Sources/ParcelKit"
    wiring, logic = source / "Dispatch.swift", source / "Label.swift"
    mapping = read(app / "mapping.json")
    tool, producer = binary / "spec-catalog", binary / "ParcelKit"
    original, domain = wiring.read_text(), logic.read_text()
    plugin = app / "Sources/ObservationMacros/Observed.swift"
    expansion = plugin.read_text()

    def guard(name, diagnosis="Resolved roles differ"):
        try:
            inspect(app, cli, contract, None)
        except ValueError as problem:
            require(diagnosis in str(problem) and name in str(problem), f"Unexpected guard: {problem}")
            print("Rejected type-correct substitution", diagnosis, name)
            return
        raise ValueError("Accepted " + name)

    def mutate(old, new):
        require(original.count(old) == 1, f"Expected one occurrence of {old}")
        wiring.write_text(original.replace(old, new))

    def demand_failure(tag, name, folder):
        reject(tag, producer, name, folder)
        expected = ["event-1.json"] if tag == "invalidProjection" else []
        require([p.name for p in (folder / "events").iterdir()] == expected and not (folder / "effects.json").exists(),
                "Unexpected report after " + tag)

    def question(root):
        folder = root / "masked"
        (folder / "events").mkdir(parents=True)
        write(folder / "request.json", request(str(uuid.uuid4()).upper(), digest(producer), app))
        shutil.copy(app / "operations/masked/order.json", folder)
        return folder

    # Exercise the binary with changed bytes after a successful build.
    for name, diagnostic in [("mapping", "staleMapping"), ("catalog", "staleCatalog")]:
        area = app / ("stale-" + name)
        folder = question(area)
        (area / "inputs").mkdir()
        shutil.copy(app / "Catalog.json", area)
        shutil.copy(app / "mapping.json", area / "inputs")
        if name == "mapping":
            links = area / "inputs/mapping.json"
            changed = read(links)
            changed["client"]["inputLink"] = changed["client"]["outputLink"]
            links.write_text(json.dumps(changed))
        else:
            with (area / "Catalog.json").open("ab") as catalog:
                catalog.write(b" ")
        demand_failure(diagnostic, "masked", folder)

    try:
        logic.write_text(domain + "\nfunc otherRenderer(_ job: PrintJob) -> Service { job.displayed }\n")
        mutate("consumer: renderLabel", "consumer: otherRenderer")
        run(*emit[:-1], app / "Substitution.swift")
        guard("otherRenderer")
        # A compromised expansion leaves the original arguments and constructor alone.
        wiring.write_text(original)
        require(expansion.count("flow.consumer($0)") == 1, "Missing substitution point")
        plugin.write_text(expansion.replace("flow.consumer($0)", "otherRenderer($0)"))
        run(*swift, "--product", "ParcelKit")
        guard("otherRenderer", "Unexpected invocation")
        plugin.write_text(expansion)
        logic.write_text(domain)
        run(*swift, "--product", "ParcelKit")

        # An unused helper must not satisfy the binding check on the real method.
        logic.write_text(domain.replace("using: templates)", "using: OtherTemplates())")
                         + "\nstruct OtherTemplates: TemplateReading { func load(for s: Service) -> Template {\n"
                         + "    Template(substitute: nil, override: nil)\n} }\n"
                         + "\nextension Binding { func unused() { _ = templates } }\n")
        guard("binding port", "Unresolved")
        logic.write_text(domain)
        mutate("bind: Binding.callAsFunction", "bind: Binding.wrong")
        wiring_add = "\nextension Binding { func wrong(_ chosen: Service) throws -> Template { try templates.load(for: chosen) } }\n"
        wiring.write_text(wiring.read_text() + wiring_add)
        reject("cannot convert", *cli, "-typecheck")

        for error, code in [
            ("no member 'transport'", "extension Binding { func probe() { _ = self.transport } }"),
            ("no member 'write'", "extension Binding { func probe() { self.templates.write() } }"),
            ("no member 'templates'", "func probe(_ site: DispatchSpec.SelectionDependencies) { _ = site.templates }"),
            ("no member 'templates'", "func probe(_ job: PrintJob) { _ = job.templates }"),
            ("missing argument", "func probe() { _ = Binding() }"),
            ("does not conform", "func probe() { _ = Binding(templates: 0) }"),
        ]:
            wiring.write_text(original + "\n" + code + "\n")
            reject(error, *cli, "-typecheck")

        # The unchanged mapping first rejects the wrong member. Re-pin the alternative deliberately.
        mutate(r"\.service", r"\.displayed")
        guard("displayed")
        mapping["client"]["bind"]["inputMember"] = "displayed"
        write(app / "changed.json", mapping)
        reject("mapping digest mismatch", *emit[:5], "changed.json", app / "Mismatch.swift")
        run(tool, "generate-local", "passport.json", "plan.json", "changed.json", "ChangedCatalog.json")
        run(tool, "emit-swift", "ChangedCatalog.json", source / "Catalog.generated.swift")
        run(*emit[:4], "ChangedCatalog.json", "changed.json", app / "Alternative.swift")
        run(*swift, "--product", "ParcelKit")
        inspect(app, cli, read(app / "ChangedCatalog.json"), app / "projection-control", app / "changed.json")
        area = app / "projection-control"
        folder = question(area)
        (area / "inputs").mkdir()
        shutil.copyfile(app / "changed.json", area / "inputs/mapping.json")
        shutil.copyfile(app / "ChangedCatalog.json", area / "Catalog.json")
        demand_failure("invalidProjection", "masked", folder)
    finally:
        logic.write_text(domain)
        plugin.write_text(expansion)
        wiring.write_text(original)
        run(tool, "emit-swift", "Catalog.json", source / "Catalog.generated.swift")
        run(*swift, "--product", "ParcelKit")
