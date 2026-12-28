"""Compare two SwiftPM executables. Run from the repository root with a new output directory."""

import argparse
import json
from pathlib import Path
import runpy
import shutil
import subprocess
import uuid

from resolved import compiler, inspect, require

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
CLIENT = Path("Examples/BoundDispatch")
BASE = runpy.run_path(str(ROOT / CLIENT / "trial.py"))
read, write, digest = (BASE[k] for k in ("read", "write", "digest"))


def stage(work):
    # Apply an explicit client diff to a disposable fixture. Python never produces Swift.
    tree = work / "stage"
    source = tree / CLIENT
    shutil.copytree(ROOT / CLIENT, source, ignore=shutil.ignore_patterns(".*", "__pycache__"))
    shutil.copyfile(HERE / "Package.swift", source / "Package.swift")
    shutil.copytree(HERE / "Sources", source / "Sources", dirs_exist_ok=True)
    subprocess.run(["patch", "-p1", "-i", HERE / "fixture.patch"], cwd=source, check=True)
    (tree / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    (tree / "Examples/Dispatch").symlink_to(ROOT / "Examples/Dispatch", target_is_directory=True)
    app = work / "macro" / CLIENT
    runpy.run_path(str(source / "trial.py"))["prepare"](app)
    return app


def check(work, scratch, cache):
    swift = ["swift", "build", "--scratch-path", scratch, "--cache-path", cache,
             "--disable-experimental-prebuilts", "--force-resolved-versions", "-j", "4"]
    for name in ("baseline", "macro"):
        folder = work / name
        folder.mkdir()
        (folder / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    # As in Tools/check-flow.py, keep the product graph and scratch directory together.
    tools = work / "baseline/Examples/RouteObservation"
    tools.mkdir(parents=True)
    shutil.copyfile(ROOT / "Examples/RouteObservation/Package.swift", tools / "Package.swift")
    shutil.copytree(ROOT / "Examples/RouteObservation/Sources", tools / "Sources")
    shutil.copyfile(ROOT / "Developer/Package.resolved", tools / "Package.resolved")
    for tool in ("spec-catalog", "spec-index"):
        subprocess.run([*swift, "--product", tool], cwd=tools, check=True)
    binary = Path(subprocess.check_output([*swift, "--show-bin-path"], cwd=tools, text=True).strip())
    BASE["check"](work / "baseline", swift, binary)

    app = stage(work)
    source = app / "Sources/ParcelKit"

    def run(*cmd):
        subprocess.run(cmd, cwd=app, check=True)

    def reject(reason, *cmd):
        probe = subprocess.run(cmd, cwd=app, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        require(probe.returncode and reason in probe.stdout, f"Expected {reason}\n{probe.stdout[-1500:]}")
        print("Rejected", reason)

    project = [binary / "spec-catalog", "generate-local", "passport.json", "plan.json"]
    catalog_source = source / "Catalog.generated.swift"
    run(*project, "mapping.json", "Catalog.json")
    run(binary / "spec-catalog", "emit-swift", "Catalog.json", catalog_source)
    run(*swift, "--product", "ParcelReview")
    run(*swift, "--product", "ParcelKit")
    require(not (source / "Flow.generated.swift").exists(), "Unexpected adapter in macro target")
    cli = compiler(app, binary, work / "modules")
    describe = ["swift", "package", *swift[2:], "describe", "--type", "json"]
    (app / "package.json").write_bytes(subprocess.check_output(describe, cwd=app))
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
    BASE["check_anchors"](app, swift, binary, reject)
    frozen = work / "macro/bin"
    frozen.mkdir()
    shutil.copy2(binary / "ParcelKit", frozen / "ParcelKit")
    BASE["exercise"](app, binary)
    require(digest(frozen / "ParcelKit") == digest(binary / "ParcelKit"), "Changed producer during exercise")
    BASE["check_test_reports"](operations)
    compare(work)
    controls(app, swift, binary, cli, contract, emit, run, reject)
    inspect(app, cli, contract, None)
    checked_sources()
    print("Checked two SwiftPM clients, nine operations each, two test selections each and both projection witnesses.")


def compare(work):
    ids, calls, event_ids = set(), set(), set()

    def matrix(app):
        result = {}
        catalog = read(app / "Catalog.json")
        mapping = read(app / "mapping.json")["client"]
        roles = [catalog["client"][r] for r in ("decision", "consumer", "output")]
        operations = app / "operations"
        for case in sorted(operations.iterdir()):
            if (case / "report.json").exists():
                report = read(case / "report.json")
                result[case.name] = {k: report[k] for k in ("admission", "mode", "criterion", "findings")}
            if not (case / "request.json").exists():
                continue
            request = read(case / "request.json")
            operation = request["operationID"]
            require(operation not in ids, "Reused operation ID")
            ids.add(operation)
            effects = read(case / "effects.json")
            result[case.name] = item = {"effects": effects, "order": read(case / "order.json"),
                                        "expected": request["expected"], "events": []}
            references = {}
            invocation = set()
            for path in sorted((case / "events").glob("*.json")):
                event = read(path)
                attrs = event["observation"]["attributes"]
                position = int(attrs["trace_sequence"])
                role = roles[position - 1]
                event_id = event["integrity"]["event_id"]
                call, sequence = event["runtime"]["invocation_id"].rsplit("-", 1)
                invocation.add(call)
                require(event_id not in event_ids and event["integrity"]["idempotency_key"] == event_id and
                        event["runtime"]["operation_id"] == operation and int(sequence) == position and
                        event["delivery"]["artifact_digest"] == request["artifactDigest"] and
                        event["delivery"]["git_sha"] == request["revision"] and
                        event["feature_passport"]["digest"] == digest(app / "passport.json") and
                        event["implementation_element_id"] == role["element"] and
                        event["feature_passport"]["probe_id"] == role["probe"], f"Wrong identity at {path}")
                event_ids.add(event_id)
                if position > 1:
                    parent = attrs[mapping["inputLink" if position == 2 else "outputLink"]]
                    require(parent == references.get(position - 1) if position - 1 in references else
                            case.name == "gap" and position == 3 and parent not in event_ids, "Bad receipt parent")
                references[position] = event_id
                item["events"].append([position, role["element"], role["probe"], role["field"], attrs[role["field"]]])
            if invocation:
                require(len(invocation) == 1 and calls.isdisjoint(invocation), "Mixed or replayed invocation")
                calls.update(invocation)
            if case.name == "refused":
                refusal = read(case / "refusal.json")
                require(refusal.pop("decisionDigest") == digest(case / "events/event-1.json"), "Stale refusal")
                item["refusal"] = refusal
                continue
            use = read(case / "use.json")
            require(use["mode"] == "provider_reported" and use["admission"] == "not_evaluated"
                    and use["context"]["operationID"] == operation, "Wrong scope")
            item["review"] = {key: use[key] for key in ("status", "findings", "matches", "admission", "mode")}
            if (case / "handoff.json").exists():
                item["handoff"] = read(case / "handoff.json")
            if (case / "label.json").exists():
                label = read(case / "label.json")
                require(label.pop("catalogDigest") == digest(app / "Catalog.json"), "Wrong catalog")
                item["label"] = label
        return result

    reference, actual = (matrix(work / branch / CLIENT) for branch in ("baseline", "macro"))
    require(len(reference) == 11 and len(ids) == 18 and reference == actual,
            f"Different cases: {[k for k in reference if reference[k] != actual.get(k)]}")
    write(work / "comparison.json", actual)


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
        write(folder / "request.json", BASE["request"](str(uuid.uuid4()).upper(), digest(producer), app))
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
