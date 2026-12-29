"""Check the generated binder with Dispatch's independent use reviewer."""

import copy
import hashlib
import json
import re
from pathlib import Path
import shutil
import subprocess
import sys
import uuid

ROOT = Path(__file__).resolve().parents[2]
DISPATCH = ROOT / "Examples/Dispatch"
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT))
from Examples.Dispatch.trial import EXPECTED, check_operation, check_test_reports, digest, read, request, require, write
sys.path.pop(0)


def prepare(app, fixture=Path(__file__).parent):
    # Reuse the Dispatch question and reviewer. Only the source revision and digests change.
    shutil.copytree(fixture, app, ignore=shutil.ignore_patterns(".*", "__pycache__"))
    shutil.copyfile(ROOT / "Developer/Package.resolved", app / "Package.resolved")
    (app / "Sources/ParcelReview").mkdir(exist_ok=True)
    shutil.copyfile(DISPATCH / "Sources/ParcelReview/Review.swift", app / "Sources/ParcelReview/Review.swift")
    files = {name: digest(app / name) for name in ("Package.swift", "Package.resolved", "binding.json")}
    for target in ("Sources", "Tests"):
        files.update({str(p.relative_to(app)): digest(p) for p in sorted((app / target).rglob("*.swift"))})
    # Local fixture identity, never a claim about a repository commit.
    revision = hashlib.sha256(json.dumps(files, sort_keys=True).encode()).hexdigest()[:40]
    write(app / "source-lock.json", {"revision": revision, "files": files})
    passport, plan, mapping = (read(DISPATCH / name) for name in ("passport.json", "plan.json", "mapping.json"))
    for element in passport["spec"]["implementation"]["elements"]:
        for anchor in element["anchors"]:
            anchor["revision"] = revision
    write(app / "passport.json", passport)
    plan["passport_digest"] = digest(app / "passport.json")
    write(app / "plan.json", plan)
    mapping["client"].update(revision=revision, planDigest=digest(app / "plan.json"), bind=read(app / "binding.json"))
    write(app / "mapping.json", mapping)
    return mapping


def check_handoff(folder, chain, case):
    # Compare observed values separately from the priority order's independent target.
    attrs = [event["observation"]["attributes"] for event in chain]
    ids = [event["integrity"]["event_id"] for event in chain]
    operation = read(folder / "request.json")["operationID"]
    require(len(set(ids)) == 3 and all(e["runtime"]["operation_id"] == operation for e in chain)
            and len({e["runtime"]["invocation_id"].rsplit("-", 1)[0] for e in chain}) == 1
            and attrs[1]["decision_event_id"] == ids[0] and attrs[2]["consumer_event_id"] == ids[1],
            "Broken handoff links")
    decision = attrs[0]["chosen_service"]
    received = attrs[1]["received_service"]
    mark = attrs[2]["printed_mark"]
    outcome = {"passedDecision": decision == received, "returnedDecision": decision.upper() == mark}
    require(outcome == {"passedDecision": case != "masked", "returnedDecision": case != "output"},
            f"Wrong handoff finding for {case}")
    write(folder / "handoff.json", outcome)


def exercise(app, binary):
    producer = binary / "ParcelKit"
    artifact = digest(producer)
    operations = app / "operations"
    inputs = operations / "inputs"
    inputs.mkdir()
    for name in ("mapping.json", "passport.json", "plan.json", "Catalog.json", "source-lock.json"):
        shutil.copyfile(app / name, inputs / name)
    shutil.copyfile(app / "Catalog.json", operations / "Catalog.json")
    cases = ["off", *EXPECTED, "direct", "refused", "standard", "choice", "output"]
    for case in cases:
        folder = operations / case
        (folder / "events").mkdir(parents=True)
        write(folder / "order.json", {"priority": case != "standard", "pieces": 2 if case == "choice" else 1})
        question = request(str(uuid.uuid4()).upper(), artifact, app)
        if case == "refused":
            question["expected"] = {"decision": "express", "failure": "unavailable", "unchanged": "STANDARD"}
        elif case == "standard":
            question["expected"] = dict.fromkeys(question["expected"], "standard")
        write(folder / "request.json", question)
    for case in cases:
        folder = operations / case
        summary = json.loads(subprocess.check_output([producer, case, folder]))
        printed = summary.pop("result")
        require(summary["droppedInputs"] == int(case == "gap"), "Wrong drop count")
        wanted = {"refused": "refused", "standard": "STANDARD", "choice": "STANDARD", "output": "STANDARD"}
        require(printed == wanted.get(case, "EXPRESS"), f"Wrong result in {case}")
        if case == "off":
            off = printed
        effects = read(folder / "effects.json")
        if case == "refused":
            # An explicit failure has its own question. No unconditional success replay here.
            events = list((folder / "events").iterdir())
            require(len(events) == 1 and events[0].name == "event-1.json", "Unexpected event after refusal")
            event = read(events[0])
            question = read(folder / "request.json")
            require(summary["failure"] == question["expected"]["failure"]
                    and event["runtime"]["operation_id"] == question["operationID"]
                    and event["observation"]["attributes"]["chosen_service"] == question["expected"]["decision"]
                    and effects == {"reads": 1, "renders": 0, "writes": 0, "label": question["expected"]["unchanged"]},
                    "Refusal touched protected state or invented a return")
            write(folder / "refusal.json", {"outcome": printed, "failure": summary["failure"],
                                            "effects": effects, "decisionDigest": digest(events[0])})
            print(case, printed, effects)
            continue
        require(effects == {"reads": 1, "renders": 1, "writes": 1, "label": printed}, f"Effects for {case}")
        report = subprocess.check_output([binary / "ParcelReview", app, folder])
        (folder / "use.json").write_bytes(report)
        use = json.loads(report)
        if case in EXPECTED:
            write(folder / "label.json", {"off": off, "on": printed, **summary})
            check_operation(operations, case, artifact)
        elif case in ("standard", "choice", "output"):
            # A standard order checks vocabulary only. The priority criterion concerns express orders.
            mismatches = {"standard": [], "choice": [1, 2, 3], "output": [3]}[case]
            require(use["status"] == ("inconsistent" if mismatches else "consistent")
                    and [event["sequence"] for event in use["events"]] == [1, 2, 3]
                    and [m["sequence"] for m in use["findings"] if m["reason"] == "mismatch"] == mismatches,
                    f"Wrong boundary for {case}")
        else:
            sequences = []
            require(use["status"] == "missing_evidence" and use["admission"] == "not_evaluated"
                    and [event["sequence"] for event in use["events"]] == sequences,
                    f"Unexpected report for {case}")
        if len(use["events"]) == 3:
            chain = [read(folder / "events" / f"event-{i}.json") for i in [1, 2, 3]]
            check_handoff(folder, chain, case)
        print(case, printed, use["status"], use["findings"])


def check_anchors(app, swift, binary, reject):
    # Fresh package description on both sides of each run, with the same scratch and cache as build.
    index = binary / "spec-index"
    describe = ["swift", "package", *swift[2:], "describe", "--type", "json"]
    snapshot = [index, "--client-snapshot", app, "package.json", "Catalog.json"]

    def describe_client():
        (app / "package.json").write_bytes(subprocess.check_output(describe, cwd=app))

    for attempt, selection in [("bound", "printsExpress"), ("filtered", "standardOrder")]:
        folder = app / "operations" / attempt
        folder.mkdir()
        describe_client()
        before = folder / "snapshot.json"
        before.write_bytes(subprocess.check_output(snapshot, cwd=app))
        xunit = folder / "tests.xml"
        subprocess.run(["swift", "test", *swift[2:], "--disable-xctest", "--filter", selection,
                        "--xunit-output", xunit], cwd=app, check=True)
        describe_client()
        report = subprocess.check_output([index, "--client-report", app, "package.json",
                                          "Catalog.json", before, xunit], cwd=app)
        (folder / "report.json").write_bytes(report)

    # Move the real consumer between two files that still belong to the selected target.
    label, run = (app / "Sources/ParcelKit" / name for name in ("Label.swift", "Run.swift"))
    original, driver = label.read_text(), run.read_text()
    declaration = original[original.index("func renderLabel"):original.index("func printMark")]
    try:
        run.write_text(driver + "\n" + declaration)
        reject("ambiguous declaration", *snapshot)
        label.write_text(original.replace(declaration, ""))
        reject("ambiguous declaration", *snapshot)
    finally:
        label.write_text(original)
        run.write_text(driver)
    print("Checked role anchors, duplicate and moved symbols, bound and filtered tests")


def check_signatures(app, swift, binary, emit, adapter, run, reject):
    folder = adapter.parent
    label = folder / "Label.swift"
    source = label.read_text()
    original = adapter.read_bytes()
    generate = [*emit, "Catalog.json", "mapping.json"]

    old_adapter = app / "Old.swift"
    old_adapter.write_text("// Generated from the pinned local catalog and mapping. Do not edit.\nfunc handWritten() {}\n")
    for path in [label, old_adapter, app / "mapping.json", app / "Catalog.json", folder / "Catalog.generated.swift"]:
        before = digest(path)
        reject("Refusing to replace" if path.suffix == ".swift" else ".swift output", *generate, path)
        require(digest(path) == before, f"Generation touched {path.name}")

    # Keep the old adapter in the target. Every failed re-generation must leave it byte-identical.
    mutations = [
        ("_ order: ParcelOrder", "order: ParcelOrder", "chooseService"),
        ("_ order: ParcelOrder", "_ order: ParcelOrder, extra: Bool = false", "chooseService"),
        ("_ order: ParcelOrder", "_ order: ParcelOrder?", "chooseService"),
        ("_ order: ParcelOrder", "_ order: Binding", "chooseService"),
        ("func renderLabel(", "func renderLabel<T>(", "renderLabel"),
        ("_ job: PrintJob", "_ job: [PrintJob]", "renderLabel"),
        ("_ job: PrintJob", "_ job: inout PrintJob", "renderLabel"),
        ("_ job: PrintJob", "_ job: PrintJob...", "renderLabel"),
        ("_ job: PrintJob", "_ job: Outer.PrintJob", "renderLabel"),
        ("-> Mark {", "async -> Mark {", "printMark"),
        ("-> Mark {", "throws -> Mark {", "printMark"),
        ("-> Mark {", "-> Recording {", "printMark"),
        ("func printMark(_ service: Service)", "func printMark(_ service: Template)", "printMark"),
    ]
    try:
        for token, replacement, symbol in mutations:
            require(source.count(token) == 1, f"Changed signature control: {token}")
            label.write_text(source.replace(token, replacement))
            reject(symbol, *generate, adapter)
            require(adapter.read_bytes() == original, "A failed generation changed the adapter")

        conditional = "\n#if DEBUG\nfunc renderLabel(_ job: PrintJob) -> Service { .standard }\n#endif\n"
        label.write_text(source + conditional)
        reject("Conditional declaration", *generate, adapter)
        label.write_text(source + "#if os(Linux)" + conditional + "#endif\n")
        reject("Conditional declaration", *generate, adapter)
        label.write_text(source + "struct Control {" + conditional + "}\nfunc helper() {" + conditional + "}\n")
        run(*generate, adapter)
        require(adapter.read_bytes() == original, "An unrelated method affected role selection")
        label.write_text(source + "\nfunc chooseService(_ another: String) -> Service { .standard }\n")
        reject("ambiguous", *generate, adapter)
        label.write_text(source)
        stale = read(app / "package.json")
        stale["path"] = str(app.parent)
        write(app / "foreign-description.json", stale)
        reject("another repository", *emit[:3], "foreign-description.json", *generate[4:], adapter)
        wrong = read(app / "package.json")
        next(t for t in wrong["targets"] if t["name"] == "ParcelKit")["type"] = "test"
        write(app / "test-target.json", wrong)
        reject("target type", *emit[:3], "test-target.json", *generate[4:], adapter)
        require(adapter.read_bytes() == original, "Invalid package changed the adapter")
    finally:
        label.write_text(source)

    # Adapter members and a type named after the module must not shadow free-function roles.
    driver = folder / "Run.swift"
    pristine = driver.read_text()
    shadows = """
    func chooseService(_ order: ParcelOrder) -> Service { .standard }
    func renderLabel(_ job: PrintJob) -> Service { .express }
    func _DispatchSpecRoleConsumer(_ job: PrintJob) -> Service { .express }
    func printMark(_ service: Service) -> Mark { .express }
"""
    try:
        (app / "shadow-control").mkdir()
        shutil.copyfile(app / "Catalog.json", app / "shadow-control/Catalog.json")
        driver.write_text(pristine + "\nextension DispatchSpecFlow {" + shadows
                          + "    enum ParcelKit {}\n}\nstruct ParcelKit {}\n")
        run(*generate, adapter)
        require(adapter.read_bytes() == original, "An adapter extension changed the selected functions")
        run(*swift, "--product", "ParcelKit")
        for name, priority, expected in [("standard", False, "STANDARD"), ("correct", True, "EXPRESS")]:
            attempt = app / "shadow-control" / name
            (attempt / "events").mkdir(parents=True)
            write(attempt / "request.json", request(str(uuid.uuid4()).upper(), digest(binary / "ParcelKit"), app))
            write(attempt / "order.json", {"priority": priority, "pieces": 1})
            summary = json.loads(subprocess.check_output([binary / "ParcelKit", name, attempt]))
            effects = read(attempt / "effects.json")
            require(summary["result"] == expected and effects["renders"] == effects["writes"] == 1
                    and effects["label"] == expected, "Shadowed a selected free function")
    finally:
        driver.write_text(pristine)

    # Change all four domain spellings together, without changing the mapping or the generator.
    texts = {p: p.read_text() for p in folder.glob("*.swift") if not p.name.endswith(".generated.swift")}
    names = {"ParcelOrder": "Shipment", "Service": "Tier", "PrintJob": "RendererJob", "Mark": "LabelMark"}
    try:
        for path, text in texts.items():
            path.write_text(re.sub(r"\b\w+\b", lambda match: names.get(match[0], match[0]), text))
        run(*generate, adapter)
        emitted = adapter.read_text()
        for old, new in names.items():
            require(re.search(r"\b" + new + r"\b", emitted) and not re.search(r"\b" + old + r"\b", emitted),
                    f"Adapter kept stale type {old}")
        run(*swift, "--product", "ParcelKit")
    finally:
        for path, text in texts.items():
            path.write_text(text)
    run(*generate, adapter)
    require(adapter.read_bytes() == original, "Signature round trip changed the adapter")
    print("Checked four source roles, declaration shapes, target ownership and guarded regeneration")


def check(work, swift, binary, capture=None):
    app = work / "Examples/BoundDispatch"
    source = app / "Sources/ParcelKit"
    mapping = prepare(app)
    tool = binary / "spec-catalog"
    project = [tool, "generate-local", "passport.json", "plan.json"]
    adapter = source / "Flow.generated.swift"

    def run(*args):
        subprocess.run(args, cwd=app, check=True)

    def reject(expected, *args):
        result = subprocess.run(args, cwd=app, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        require(result.returncode and expected in result.stdout, f"Expected {expected} in {result.stdout[-1500:]}")

    run(*project, "mapping.json", "Catalog.json")
    run(tool, "emit-swift", "Catalog.json", source / "Catalog.generated.swift")
    run(*swift, "--product", "spec-index")
    help_text = subprocess.check_output([binary / "spec-index", "--emit-flow", "--help"], cwd=app, text=True)
    require("swift package describe" in help_text and "input member" in help_text and "consumer" in help_text,
            "Expected a regeneration example and declaration roles")
    describe = ["swift", "package", *swift[2:], "describe", "--type", "json"]
    (app / "package.json").write_bytes(subprocess.check_output(describe, cwd=app))
    emit = [binary / "spec-index", "--emit-flow", app, "package.json"]
    run(*emit, "Catalog.json", "mapping.json", adapter)
    run(*emit, "Catalog.json", "mapping.json", adapter)
    run(*emit, "Catalog.json", "mapping.json", "Repeated.swift")
    require(adapter.read_bytes() == (app / "Repeated.swift").read_bytes(), "Unstable flow generation")
    header = adapter.read_text().split("import Foundation", 1)[0]
    for expected in ["spec-index --emit-flow", "SwiftPM target ParcelKit", "Sources/ParcelKit/Label.swift", "chooseService", "renderLabel",
                     "printMark", "ParcelOrder", "Service", "PrintJob", "Mark", "PrintJob.service",
                     "templates: TemplateReading"]:
        require(expected in header, f"Missing flow provenance for {expected}")
    require(str(app) not in adapter.read_text() and not re.search(r"\bFlow(Request|Decision|Input|Output)\b",
            adapter.read_text()), "Machine path or conventional names leaked into the adapter")
    run(*swift, "--product", "ParcelReview")
    run(*swift, "--product", "ParcelKit")
    for name, expected in read(app / "source-lock.json")["files"].items():
        require(digest(app / name) == expected, f"Changed client source: {name}")
    (app / "operations").mkdir()
    check_anchors(app, swift, binary, reject)
    if capture:
        capture(app, binary)
    else:
        exercise(app, binary)
        check_test_reports(app / "operations")
    check_signatures(app, swift, binary, emit, adapter, run, reject)

    for mutation in ("name", "member", "owner", "extra", "null", "blank", "nested", "foreign"):
        changed = copy.deepcopy(mapping)
        binding = changed["client"]["bind"]
        if mutation == "nested":
            changed["client"]["decision"]["requires"] = ["template.read"]
        elif mutation == "foreign":
            changed["client"]["consumer"]["bind"] = binding
        elif mutation == "null":
            changed["client"]["bind"] = None
        elif mutation == "blank":
            binding["port"]["capability"] = "  "
        elif mutation == "name":
            binding["port"]["name"] = "foreign.reader"
        elif mutation == "member":
            binding["inputMember"] = "service ?? .express"
        elif mutation == "owner":
            changed["ports"] = [binding["port"]]
            changed["client"]["requires"] = [binding["port"]["capability"]]
        else:
            binding["other"] = "service"
        write(app / f"{mutation}.json", changed)
        reject("one binding port", *project, f"{mutation}.json", "Invalid.json")

    # A mismatched decision type cannot be used for the input even with a fresh digest.
    changed = copy.deepcopy(mapping)
    changed["client"]["bind"]["inputMember"] = "templateOverride"
    write(app / "wrong.json", changed)
    reject("mapping digest mismatch", *emit, "Catalog.json", "wrong.json", adapter)
    run(*project, "wrong.json", "Other.json")
    run(tool, "emit-swift", "Other.json", source / "Catalog.generated.swift")
    run(*emit, "Other.json", "wrong.json", adapter)
    reject("optional", *swift, "--product", "ParcelKit")

    # This member has the right type and a plausible value. Check actual renderer entry.
    changed["client"]["bind"]["inputMember"] = "displayed"
    write(app / "masked-member.json", changed)
    run(*project, "masked-member.json", "Other.json")
    run(tool, "emit-swift", "Other.json", source / "Catalog.generated.swift")
    run(*emit, "Other.json", "masked-member.json", adapter)
    run(*swift, "--product", "ParcelKit")
    folder = app / "projection-control"
    (folder / "events").mkdir(parents=True)
    write(folder / "request.json", request(str(uuid.uuid4()).upper(), digest(binary / "ParcelKit"), app))
    write(folder / "order.json", {"priority": True, "pieces": 1})
    reject("invalidProjection", binary / "ParcelKit", "masked", folder)

    run(tool, "emit-swift", "Catalog.json", source / "Catalog.generated.swift")
    run(*emit, "Catalog.json", "mapping.json", adapter)
    probe = source / "Invalid.swift"
    for field, text in [
        ("no member 'transport'", "extension DispatchSpecFlow.Binding { func probe() { _ = deps.transport } }"),
        ("no member 'write'", "extension DispatchSpecFlow.Binding { func probe() { deps.templates.write() } }"),
        ("no member 'templates'", "func probe(_ deps: DispatchSpec.SelectionDependencies) throws { "
                                  "_ = try loadTemplate(.express, using: deps.templates) }"),
        ("no member 'deps'", "func probe(_ job: PrintJob) { _ = job.deps.templates }"),
        ("missing argument", "func probe() { _ = DispatchSpecFlow.BindingDependencies() }"),
        ("does not conform", "func probe() { _ = DispatchSpecFlow.BindingDependencies(templates: 0) }"),
    ]:
        probe.write_text(text + "\n")
        reject(field, *swift, "--product", "ParcelKit")
    probe.unlink()
    run(*swift, "--product", "ParcelKit")
    print("Bound flow: invalid maps, projections and wiring rejected")
