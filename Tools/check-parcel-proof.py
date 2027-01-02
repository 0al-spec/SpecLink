"""Exercise the parcel address generator in a standalone, disposable SwiftPM client."""

import argparse
from contextlib import contextmanager
from hashlib import sha256
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys

from parcel_setup import generate, setup_controls

ROOT = Path(__file__).resolve().parents[1]
EXAMPLE = ROOT / "Examples/ParcelProof"
NODE = ROOT / ".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0050.yaml"
KIT = Path("Sources/ParcelKit")
LABEL = KIT / "Label.swift"
ADDRESSES = KIT / "Proof.generated.swift"
FLOW = KIT / "Flow.generated.swift"


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def digest(path):
    return "sha256:" + sha256(path.read_bytes()).hexdigest()


def load(path):
    return json.loads(path.read_bytes())


def save(path, value):
    path.write_text(json.dumps(value, sort_keys=True, indent=2) + "\n")


def invoke(*parts, cwd=ROOT, reject=""):
    result = subprocess.run(parts, cwd=cwd, capture_output=True, text=True, timeout=1800)
    if reject:
        require(result.returncode == 1 and reject in result.stderr and not result.stdout,
                f"Expected rejection {reject}: {result.stderr[-1000:]}")
    elif result.returncode:
        raise ValueError(f"{parts[:3]} failed ({result.returncode}): {(result.stdout + result.stderr)[-3000:]}")
    return result.stdout


def check_compilation(result, expected, line):
    # swiftc's LLVM format fixes the location on the same line as the primary diagnostic.
    # Only this source and this expression may fail. A failing import is a setup error.
    errors = [row for stream in (result.stderr, result.stdout) for row in stream.splitlines() if "error:" in row]
    pattern = rf"Forbidden\.swift:{line}:[1-9][0-9]*: error: (.+)"
    if not expected and result.returncode == 0 and not errors:
        return
    # Toolchains can qualify imported types with their defining Swift module.
    if expected and result.returncode == 1 and len(errors) == 1:
        hit = re.fullmatch(pattern, errors[0])
        if hit and re.sub(r"\b(?:ParcelKit|SpecLink)\.", "", hit[1]) == expected:
            return
    # Summarize known failure modes. Compiler output can contain paths, source or private input.
    causes = []
    for row in errors[:3]:
        cause = "wrong diagnostic" if re.fullmatch(pattern, row) else "outside expected location"
        for hint in ("no such module", "not compiled for testing", "missing required module",
                     "unknown argument", "cannot find", "has no member", "cannot convert value",
                     "missing argument", "failed to build module", "unable to load", "could not load"):
            if hint in row:
                cause += " (" + hint + ")"
                break
        causes.append(cause)
    requirement = expected or "successful reader typecheck"
    raise ValueError(f"Forbidden.swift:{line}: expected {requirement}, swiftc exit {result.returncode}, "
                     f"{len(errors)} errors, {causes or ['no compiler diagnostic']}")


def swift(package, action, *flags):
    path, mode = (ROOT / "Developer", ARGS.tools) if package == "developer" else (package, ARGS.client)
    return ["swift", action, "--package-path", path, "--scratch-path", mode,
            "--cache-path", ARGS.cache, "--force-resolved-versions", "--disable-experimental-prebuilts",
            "-j", "4", *flags]


def tools():
    for name in ("spec-proof", "spec-catalog", "spec-index"):
        invoke(*swift("developer", "build", "--product", name))
    products = Path(invoke(*swift("developer", "build", "--show-bin-path")).strip()).resolve(strict=True)
    require(products.is_relative_to(ARGS.tools), "unexpected product path")
    return products


def copy_client(work):
    for source in ("Developer", "Dependencies"):
        (work / source).symlink_to(ROOT / source, target_is_directory=True)
    app = work / EXAMPLE.relative_to(ROOT)
    shutil.copytree(EXAMPLE, app, ignore=shutil.ignore_patterns(".swiftpm", ".build", "__pycache__"))
    return app


def describe(app):
    data = invoke(*swift(app, "package", "describe", "--type", "json"), cwd=app)
    (app / "package.json").write_text(data)


def compile_graph(app, tools):
    config = [app, NODE]
    proof = tools / "spec-proof"
    index = tools / "spec-index"
    files = [app, "package.json", "Catalog.json"]
    report = json.loads(invoke(proof, "inspect", *config))
    invoke(tools / "spec-catalog", "generate-local", "passport.json", "plan.json", "mapping.json", "Catalog.json", cwd=app)
    describe(app)
    invoke(index, "--emit-flow", *files, "mapping.json", FLOW, cwd=app)
    (app / ADDRESSES).write_text(invoke(proof, "generate", *config))
    describe(app)
    (app / "snapshot.json").write_text(invoke(index, "--client-snapshot", *files, cwd=app))
    invoke(proof, "verify", *config)
    require(report["catalogDigest"] == digest(app / "Catalog.json"), "address and operation select different catalogs")
    return report, {str(p): digest(app / p) for p in [FLOW, ADDRESSES, Path("Catalog.json")]}


def validate_trace(item, proof):
    retained, dropped = item["samples"], item["dropped"]
    require(item["test"] == proof["clientTest"] and item["catalog"] == proof["catalogDigest"] and
            item["binding"] == proof["binding"] and item["source"] == proof["criterion"]["revision"] and
            item["criterion"] == proof["criterion"]["pointer"], "different receipt scope")
    require(all(len(entry["codes"]) == 1 for entry in retained) and
            all(not entry["codes"] and entry["role"] == "input" for entry in dropped), "drop synthesized a code")
    sequence = retained[:1] + dropped + retained[1:]
    if item["mode"] == "disabled":
        require(not sequence, "disabled callback published samples")
        return
    refusal = item["trial"] == "refusal"
    expected = ["decision"] if refusal else ["decision", "input", "output"]
    require([event["role"] for event in sequence] == expected, "wrong operation boundaries")
    require(len(dropped) == int(item["mode"] == "loseArgument" and not refusal), "foreign drop")
    require(len({x["call"] for x in sequence}) == 1 and
            all(x["operation"] == item["operation"] for x in sequence), "cross-operation events")
    require(len({x["event"] for x in sequence}) == len(sequence), "replayed point")
    for index, event in enumerate(sequence):
        require(event["after"] == ([] if index == 0 else [sequence[index-1]["event"]]), "foreign parent reference")
    if item["trial"] == "masked" and not dropped:
        require(item["received"] == retained[1]["codes"] != retained[0]["codes"] and
                item["finding"]["first"] == "consumer_input", "masked transfer lacks entry witness")


def exercise(app, trial, mutation=False):
    census = ARGS.work / (trial + ".xml")
    flags = ["--disable-xctest", "--xunit-output", census]
    if mutation:
        flags += ["-Xswiftc", "-DSEEDED_CHOICE"]
    index = ARGS.products / "spec-index"
    files = [app, "package.json", "Catalog.json"]
    describe(app)
    snapshot = ARGS.work / (trial + ".snapshot.json")
    snapshot.write_text(invoke(index, "--client-snapshot", *files, cwd=app))
    before = digest(app / FLOW)
    raw = invoke(*swift(app, "test", *flags), cwd=app)
    require(before == digest(app / FLOW), "flow changed during execution")
    runs = [json.loads(s.split("|", 1)[1]) for s in raw.splitlines() if s.startswith("HANDOFF|")]
    lines = [s for s in raw.splitlines() if s.startswith("PARCEL|")]
    require(len(lines) == len(runs) == 21 and len({tuple(row.split("|")[1:3]) for row in lines}) == 21,
            f"{trial}: incomplete or repeated case matrix")
    describe(app)
    report = json.loads(invoke(index, "--client-report", *files, snapshot, census, cwd=app))
    pins = json.loads(invoke(ARGS.products / "spec-proof", "inspect", app, NODE))
    test, = report["findings"]
    require(test["status"] == "passed" and test["test"] == pins["clientTest"] + "()" and
            test["obligation"] == pins["testKey"] and test["criterion"] == pins["criterionID"] and
            report["xunitDigest"] == digest(census), "binding test did not run in this attempt")
    seen = set()
    for receipt in runs:
        validate_trace(receipt, pins)
        require(receipt["operation"] not in seen, "reused operation ID")
        seen.add(receipt["operation"])
    require({tuple(row.split("|")[1:3]) for row in lines} == {(r["trial"], r["mode"]) for r in runs},
            "different case identities")
    save(ARGS.work / (trial + ".links.json"), dict(
        binding=pins["binding"], catalog=pins["catalogDigest"], profile=pins["profile"],
        source=pins["sourceDigest"], plan=pins["planDigest"], controls=digest(app / "Proof.json"),
        test_report=report, mapping=pins["mappingDigest"], graph=pins["criterion"], flow=before, attempts=runs))
    (ARGS.work / (trial + ".log")).write_text(raw)
    # Discard fresh UUIDs and keep observed values, including loss boundaries, for cross-build comparison.
    def stable(item):
        samples = [(point["role"], point["codes"]) for point in item["samples"]]
        return dict(entry=item["received"], samples=samples, lost=[step["role"] for step in item["dropped"]],
                    outcome=item["outcome"], finding=item["finding"])
    projected = {(item["trial"], item["mode"]): stable(item) for item in runs}
    return sorted(lines), projected


def test_product(directory):
    # SwiftBuild's Linux launcher loads the tests from the adjacent shared object.
    runner = directory / "ParcelChecks-test-runner"
    library = directory / "ParcelChecks.so"
    bundles = [directory / "ParcelChecks.xctest", directory / "ParcelProofPackageTests.xctest"]
    candidates = [p for p in directory.iterdir() if p.name.endswith((".xctest", "-test-runner", "Tests.so"))
                  or p == library]
    names = sorted(p.name for p in candidates)
    if set(candidates) == {runner, library}:
        parts = dict(artifact=library, runner=runner)
    else:
        require(len(candidates) == 1 and candidates[0] in bundles, f"expected one Swift test product: {names}")
        test = candidates[0]
        if test.is_dir():
            test = test / "Contents/MacOS" / test.stem
        parts = dict(artifact=test)
    for path in parts.values():
        require(path.is_file() and path.stat().st_size > 0, f"incomplete Swift test product: {path}")
    return {key: digest(path) for key, path in parts.items()}


def composition(app, provider):
    root = app / KIT / "Run.swift"
    operation = app / LABEL
    if provider == "remote":
        old = root.read_text()
        require(old.count("    LocalTemplates()") == 1, "unreviewed provider selection")
        root.write_text(old.replace("    LocalTemplates()", "    RemoteTemplates(state: .current)"))
    rows = exercise(app, provider)
    output = Path(invoke(*swift(app, "build", "--show-bin-path"), cwd=app).strip())
    return rows, dict(provider=provider, **test_product(output), composition=digest(root),
                      generation=digest(app / FLOW), rule=digest(operation))


@contextmanager
def substitute(file, text):
    original = file.read_bytes()
    try:
        file.write_text(text)
        yield
    finally:
        file.write_bytes(original)


def compilation_controls(app):
    # The client just ran its tests. Reuse that exact debug module, including macro
    # expansions. Run the compiler directly so SwiftBuild cannot suppress or reformat errors.
    products = Path(invoke(*swift(app, "build", "--show-bin-path"), cwd=app).strip())
    require(products.resolve(strict=True).is_relative_to(ARGS.client), "unexpected client artifacts")
    sample = ARGS.work / "Forbidden.swift"
    command = ["swiftc", "-typecheck", "-swift-version", "6", "-locale", "en", "-no-color-diagnostics",
               "-diagnostic-style", "llvm", "-I", products, "-I", products / "Modules", sample.name]
    imports = "import SpecLink\n@testable import ParcelKit\n"

    def check(name, source, message):
        sample.write_text(imports + source + "\n")
        result = subprocess.run(command, cwd=ARGS.work, capture_output=True, text=True, timeout=300)
        (ARGS.work / (name + ".log")).write_text(result.stderr + result.stdout)
        check_compilation(result, message, (imports + source).count("\n") + 1)

    check("valid-reader", "func good(_ d: Binding.Dependencies, _ s: Service) throws { "
          "_ = try loadTemplate(s, using: d.templates) }", "")
    failures = [
        ("missing-reader", "func bad() { _ = DispatchSpec.BindingDependencies() }",
         "missing argument for parameter 'templates' in call"),
        ("chooser-read", "func bad(_ d: DispatchSpec.SelectionDependencies, _ s: Service) throws { "
         "_ = try loadTemplate(s, using: d.templates) }",
         "value of type 'DispatchSpec.SelectionDependencies' has no member 'templates'"),
        ("renderer-read", "func bad(_ job: PrintJob) throws { "
         "_ = try loadTemplate(job.service, using: job.templates) }",
         "value of type 'PrintJob' has no member 'templates'"),
        ("write", "func bad(_ d: Binding.Dependencies) { d.templates.save() }",
         "value of type 'any TemplateReading' has no member 'save'"),
        ("role-cross", "func bad(_: ParcelProof.Address<DecisionPoint.Choice, Service>) {}\n"
         "func crossed() { bad(ParcelProof.argument) }",
         "cannot convert value of type 'ParcelProof.Address<DecisionPoint.Argument, Service>' to expected "
         "argument type 'ParcelProof.Address<DecisionPoint.Choice, Service>'")
    ]
    for name, source, message in failures:
        check(name, source, message)
    return [label for label, _, _ in failures]


def generation_controls(app, tools):
    pins = app / "Proof.json"
    cli = tools / "spec-proof"
    rejected = []

    def deny(name, message):
        invoke(cli, "generate", app, NODE, reject=message)
        rejected.append(name)

    with substitute(pins, json.dumps(dict(load(pins), source="sha256:" + "0" * 64))):
        deny("stale-source", "Label.swift")
    passport = app / "passport.json"
    with substitute(passport, passport.read_text() + " "):
        deny("stale-passport", "passport.json")
    binding = app / "mapping.json"
    for label, select, changed, error in [
        ("wrong-owner", "owner", dict(element="choose"), "owner"),
        ("no-owner", "owner", None, "owner"),
        ("write-capability", "port", dict(capability="template.write"), "port"),
        ("wrong-interface", "port", dict(interface="TemplateWriting"), "port"),
        ("masked-projection", "inputMember", "templateOverride", "inputMember")
    ]:
        rules = load(binding)
        body = rules["client"]["bind"]
        if changed is None:
            del body[select]
        elif isinstance(changed, str):
            body[select] = changed
        else:
            body[select].update(changed)
        with substitute(binding, json.dumps(rules)):
            with substitute(pins, json.dumps(dict(load(pins), mapping=digest(binding)))):
                deny(label, error)

    declaration = app / "Ontology/package.yaml"
    original = declaration.read_text()
    with substitute(declaration, original + "\n"):
        deny("stale-ontology", "Ontology/package.yaml")
    for label, before, after, refusal in [
        ("foreign-role", "subject: LabelRenderer", "subject: JobBinder", "relations/supplied"),
        ("foreign-action", "action: ReceiveService", "action: ReturnMark", "relations/supplied"),
        ("wrong-object", "object: LabelTemplate", "object: LabelMark", "relations/reads"),
        ("wrong-reference", "target: Service", "target: LabelMark", "ReadTemplate/fields/service"),
        ("unknown-term", "    Service:", "    NewTerm:", "classes")
    ]:
        require(original.count(before) == 1, "wrong negative-control pattern")
        with substitute(declaration, original.replace(before, after)):
            with substitute(pins, json.dumps(dict(load(pins), ontology=digest(declaration)))):
                deny(label, refusal)

    for label, field in [("foreign-target", "target"), ("foreign-test", "test")]:
        with substitute(pins, json.dumps(dict(load(pins), **{field: "Other"}))):
            invoke(cli, "verify", app, NODE, reject="target" if field == "target" else "foreign test")
            rejected.append(label)
    with substitute(pins, json.dumps(dict(load(pins), owner="Other.callAsFunction"))):
        deny("foreign-owner-identity", "Proof.json#/profile")
    with substitute(pins, json.dumps(dict(load(pins), module="OtherKit"))):
        deny("foreign-module", "target")
    source = app / LABEL
    with substitute(source, source.read_text() + "\n"):
        with substitute(pins, json.dumps(dict(load(pins), source=digest(source)))):
            deny("stale-anchor-after-repin", "stale passport Swift anchor")

    def ledger(name, contents):
        bad = ARGS.work / (name + ".yaml")
        bad.write_bytes(contents)
        return bad

    stale = ledger("old-node", NODE.read_bytes() + b"\n")
    invoke(cli, "generate", app, stale, reject="revision")
    rejected.append("old-node")
    for label, field, value, hint in [
        ("criterion-range", "pointer", "/acceptance/77", "criterion"),
        ("criterion-cross", "pointer", "/acceptance/0", "criterion"),
        ("foreign-revision", "id", "OTHER-SPEC-0050", "SpecGraph")
    ]:
        record = load(pins)
        record["node"][field] = value
        with substitute(pins, json.dumps(record)):
            deny(label, hint)

    config = load(pins)
    config["declarations"][0]["relation"] = config["declarations"][1]["relation"]
    with substitute(pins, json.dumps(config)):
        deny("ambiguous-selection", "declarations")
    config = load(pins)
    config["declarations"][1]["symbol"] = config["declarations"][2]["symbol"]
    with substitute(pins, json.dumps(config)):
        deny("foreign-symbol", "declarations")
    claims = load(passport)
    implementation = claims["spec"]["implementation"]
    implementation["bindings"].append(implementation["bindings"][0])
    with substitute(passport, json.dumps(claims)):
        with substitute(pins, json.dumps(dict(load(pins), passport=digest(passport)))):
            deny("duplicated-binding", "passport.json")

    # All bytes in this control have fresh pins. The Swift declaration is still ambiguous.
    with substitute(source, source.read_text() + "\nfunc renderLabel(_ other: PrintJob) -> Service { other.storage }\n"):
        reviewed = [app / f for f in ["Proof.json", "plan.json", "passport.json", "mapping.json", "Catalog.json"]]
        saved = {item: item.read_bytes() for item in reviewed}
        try:
            revise(app)
            invoke(tools / "spec-catalog", "generate-local", "passport.json", "plan.json", "mapping.json",
                   "Catalog.json", cwd=app)
            invoke(tools / "spec-index", "--emit-flow", app, "package.json", "Catalog.json", "mapping.json",
                   FLOW, cwd=app, reject="ambiguous")
            rejected.append("ambiguous-renderer")
        finally:
            for item, data in saved.items():
                item.write_bytes(data)
    return rejected


def lines(source):
    return sum(bool(line.strip()) and not line.strip().startswith("//") for line in source.splitlines())


def authoring(client, proof):
    swift = sorted([*EXAMPLE.rglob("Sources/**/*.swift"), *EXAMPLE.rglob("Tests/**/*.swift")])
    authored = "\n".join(p.read_text() for p in swift)
    selectors = load(EXAMPLE / "Proof.json")
    feature = load(EXAMPLE / "passport.json")
    binding = load(EXAMPLE / "mapping.json")
    reviewed = [EXAMPLE / p for p in ["Proof.json", "Ontology/package.yaml", "passport.json", "plan.json", "mapping.json"]]
    # Declarations are counted per reviewed object, irrespective of their number of lines.
    identities = [selectors["node"]["id"], selectors["scenario"], selectors["node"]["pointer"],
                  selectors["criterion"], selectors["capability"], binding["client"]["binding"],
                  feature["metadata"]["passport_id"]]
    identities += [entry["id"] for entry in feature["spec"]["implementation"]["elements"]]
    identities += [entry["id"] for entry in feature["spec"]["evidence"]["probes"]]
    identities += [f"parcel:{row['relation']}" for row in selectors["declarations"]]
    quoted = [f'"{value}"' for value in sorted(set(identities))]
    control = (EXAMPLE / "Controls/Explicit.swift").read_text()
    def measurements(program):
        return {"copied_ids": sum(program.count(value) for value in quoted),
                "hand_wired_calls": program.count("DecisionFlow.observe("),
                "swift_lines": lines(program)}
    generated = measurements(authored)
    explicit = measurements(authored + "\n" + control)
    require(generated["copied_ids"] == generated["hand_wired_calls"] == 0 and explicit["hand_wired_calls"] == 1,
            "authoring controls no longer isolate the hand-wired call")
    common = {str(ADDRESSES): lines((client / ADDRESSES).read_text())}
    implicit_lines = lines((client / FLOW).read_text())
    require("DecisionFlow.observe(" in (client / FLOW).read_text(), "missing generated observed operation")
    declarations = {str(p.relative_to(EXAMPLE)): lines(p.read_text()) for p in reviewed}
    occurrences = {entry: sum(p.read_text().count(entry) for p in reviewed) for entry in quoted}
    plan = load(EXAMPLE / "plan.json")
    planned = {plan[key]["element_id"] for key in ["decision", "consumer", "output"]}
    roles = {role["element"] for role in proof["roles"]}
    emitted = (client / ADDRESSES).read_text()
    require(planned == roles and len(roles) == len(selectors["declarations"]) and
            all(emitted.count(f'elementID: "{element}"') == 1 for element in roles),
            "different planned and emitted observations")
    binding = binding["client"]["bind"]
    element = binding["owner"]["element"]
    owners = [x for x in feature["spec"]["implementation"]["elements"] if x["id"] == element]
    require(len(owners) == 1 and owners[0]["anchors"][0]["symbol"] == proof["reader"] and
            f'let `{binding["port"]["name"]}`: any `{binding["port"]["interface"]}`' in emitted,
            "missing binding dependency")
    return dict(generated=generated, explicit=explicit,
                generated_adapter_lines=implicit_lines, explicit_adapter_lines=lines(control),
                emitted_common=common, declarations=declarations, reviewed_references=occurrences,
                identity_literals_in_mapping=sum(occurrences.values()),
                setup={f: lines((EXAMPLE / f).read_text()) for f in ["Package.swift", "Package.resolved"]},
                authored_files={str(p.relative_to(EXAMPLE)): lines(p.read_text()) for p in swift + reviewed},
                inventory_size=len(quoted), generated_files={str(p): lines((client / p).read_text()) for p in (ADDRESSES, FLOW)},
                driver_lines=lines(Path(__file__).read_text()), author_actions=["review pins and joins",
                "write domain code and select providers", "verify independent expectations and run the check"],
                planned_roles=len(planned), generated_roles=len(roles), binding_owners=len(owners),
                declared=dict(probes=len(feature["spec"]["evidence"]["probes"]), elements=len(
                    feature["spec"]["implementation"]["elements"]), role_joins=len(selectors["declarations"])),
                initial_manual_transfers="unavailable", initial_action_count="unavailable",
                initial_model_calls="unavailable", initial_tokens="unavailable")


def check(args):
    require(not args.work.exists() and not args.work.is_relative_to(ROOT), "Use a new isolated work directory")
    args.work.mkdir(parents=True)
    for path in [args.cache, args.tools, args.client]:
        require(not path.is_relative_to(ROOT) and not ROOT.is_relative_to(path), "Use external SwiftPM paths")
        path.mkdir(parents=True, exist_ok=True)
    require(len({args.cache, args.tools, args.client}) == 3, "Use separate tools, client and cache directories")
    candidate = generate(args.work / "candidate")
    candidate["controls"] = setup_controls(args.work / "setup-controls")
    args.products = programs = tools()
    client = copy_client(args.work)
    domain = client / LABEL
    reviewed = [Path(f) for f in ("Proof.json", "mapping.json", "passport.json", "plan.json",
                                      "Ontology/package.yaml")] + [LABEL]
    stamps = {str(path): digest(client / path) for path in reviewed}
    proof, original = compile_graph(client, programs)
    save(args.work / "inspect.json", proof)
    generated, local = composition(client, "generated")
    root = client / KIT / "Run.swift"
    with substitute(root, root.read_text()):
        rows, remote = composition(client, "remote")
    require(generated == rows and local["artifact"] != remote["artifact"] and
            local["composition"] != remote["composition"] and local["generation"] == remote["generation"] and
            local["rule"] == remote["rule"], "wrong provider build or different flow")
    counts = authoring(client, proof)
    counts["candidate"] = candidate
    rejected = generation_controls(client, programs)
    denied = compilation_controls(client)
    manual = (client / "Controls/Explicit.swift").read_text()
    with substitute(client / FLOW, manual):
        reference = exercise(client, "explicit")
        require(generated == reference, "different effects or findings under explicit wiring")

    # Mutate only the disposable application, then get both paths to the same reviewed fault.
    original_text = domain.read_text()
    expression = "{ $0.priority }"
    require(original_text.count(expression) == 1, "ambiguous predicate control")
    backups = {p: p.read_bytes() for p in (domain, client / "passport.json", client / "plan.json",
                                             client / "mapping.json", client / "Proof.json")}
    try:
        # An apparently perfect code sequence after projection cannot overrule renderer storage.
        require(original_text.count("return storage") == 1, "ambiguous projection control")
        domain.write_text(original_text.replace("return storage", "return template.display(storage)"))
        revise(client)
        compile_graph(client, programs)
        command = swift(client, "test", "--disable-xctest", "--filter", "parity")
        result = subprocess.run(command, cwd=client, capture_output=True, text=True, timeout=300)
        negative = result.stdout + result.stderr
        (args.work / "false-projection.log").write_text(negative)
        rows = [json.loads(line.split("|", 1)[1]) for line in negative.splitlines() if line.startswith("HANDOFF|")]
        masked, = [r for r in rows if r["trial"] == "masked" and r["mode"] == "record"]
        require(result.returncode == 1 and masked["finding"]["transfer"] == "untrusted_projection" and
                masked["received"] == [1] and [point["codes"] for point in masked["samples"]] == [[2], [2], [20]],
                "false projection escaped the application witness")
        masked_fault = masked["finding"]
        domain.write_text(original_text.replace(expression, "{ $0.priority && $0.pieces == 1 }"))
        revise(client)
        compile_graph(client, programs)
        mutant = exercise(client, "generated-choice-fault", True)
        with substitute(client / FLOW, manual):
            baseline = exercise(client, "explicit-choice-fault", True)
        require(mutant == baseline, "different control findings")
        require(any(row.endswith("|violated|consistent|none") for row in mutant[0]) and
                not any(row.endswith("|violated|consistent|none") for row in generated[0]),
                "expected a distinct, faithfully transferred choice fault")
    finally:
        for file, payload in backups.items():
            file.write_bytes(payload)
    for file in [FLOW, ADDRESSES, Path("Catalog.json")]:
        (client / file).unlink()
    require(stamps == {str(path): digest(client / path) for path in reviewed}, "replay changed reviewed bytes")
    second, regenerated = compile_graph(client, programs)
    require(original == regenerated and proof == second, "nondeterministic regeneration")
    require(generated == exercise(client, "repeat"), "different replay findings")
    rows, matrix = generated
    masked = matrix["masked", "record"]
    save(args.work / "report.json", dict(
        adapter=original, case_count=len(rows), parity=True, revision=proof["criterion"]["revision"],
        reviewed_inputs=stamps, projection_control=masked_fault, providers=[local, remote], output=rows,
        linked_test=proof["clientTest"], rejected=rejected, compile_failures=denied, work=counts,
        scope="local", trust="provider_reported", admission="not_evaluated", bdd_verdict="not_evaluated"))
    print(f'Explain {args.work / "generated.links.json"} • trial=masked mode=record')
    print(f'{proof["clientTest"]} | {proof["binding"]} | masked: {masked["samples"]} → {masked["finding"]["first"]}')
    print(f"ParcelProof: {len(rows)} matching rows per path; {len(rejected)} generation refusals; "
          f"{len(denied)} compiler refusals; pin-stable replay. Report: {args.work / 'report.json'}")


def revise(app):
    # Only a disposable fault control gets a different local declaration revision.
    source = digest(app / LABEL)
    revision = source
    passport = load(app / "passport.json")
    for element in passport["spec"]["implementation"]["elements"]:
        for anchor in element["anchors"]:
            anchor["revision"] = revision
    save(app / "passport.json", passport)
    save(app / "plan.json", dict(load(app / "plan.json"), passport_digest=digest(app / "passport.json")))
    mapping = load(app / "mapping.json")
    mapping["client"].update(revision=revision, planDigest=digest(app / "plan.json"))
    save(app / "mapping.json", mapping)
    save(app / "Proof.json", dict(load(app / "Proof.json"), source=source,
         passport=digest(app / "passport.json"), plan=digest(app / "plan.json"), mapping=digest(app / "mapping.json")))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    parser.add_argument("--scratch-path", type=Path, required=True)
    parser.add_argument("--cache-path", type=Path, required=True)
    parser.add_argument("--developer-scratch-path", type=Path)
    ARGS = parser.parse_args()
    ARGS.work = ARGS.work.resolve()
    ARGS.cache = ARGS.cache_path.resolve()
    ARGS.tools = (ARGS.developer_scratch_path or ARGS.scratch_path / "developer").resolve()
    ARGS.client = (ARGS.scratch_path if ARGS.developer_scratch_path else ARGS.scratch_path / "client").resolve()
    try:
        os.umask(0o077)
        check(ARGS)
    except (ValueError, OSError, KeyError, subprocess.SubprocessError) as issue:
        sys.exit(f"ParcelProof: {issue}")
