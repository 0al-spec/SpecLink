"""Run the SDK owner with the source-indexed adapter and independent ParcelReview."""

import json
import shutil
import uuid
from pathlib import Path

from Examples.BoundDispatch.trial import digest, read, request, write

from ..FlowChecks import dispatch
from ..FlowChecks.dispatch import FLOW, SOURCE
from ..FlowChecks.harness import call, compiler, describe, reject, require

HERE = Path(__file__).resolve().parent


def replace(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def stage(folder, scope=False, override=None):
    fixture = dispatch.stage(folder, HERE)
    if scope:
        label = fixture / SOURCE / "Label.swift"
        label.write_text(label.read_text().replace("@Implements(", "@SpecScope("))
    if override:
        override(fixture)

    app = dispatch.prepare(folder, fixture)
    mapping = read(app / "mapping.json")
    passport = read(app / "passport.json")
    implementation = passport["spec"]["implementation"]
    owner = read(HERE / "owner.json")
    owner["anchors"][0]["revision"] = mapping["client"]["revision"]
    implementation["elements"].append(owner)
    bound, = [b for b in implementation["bindings"] if b["id"] == mapping["client"]["binding"]]
    bound["element_ids"].append(owner["id"])
    replace(app / "passport.json", passport)
    plan = read(app / "plan.json")
    plan["passport_digest"] = digest(app / "passport.json")
    replace(app / "plan.json", plan)
    mapping["client"]["planDigest"] = digest(app / "plan.json")
    replace(app / "mapping.json", mapping)
    return app


def project(app, swift, binary):
    dispatch.project(app, binary)
    describe(app, swift)
    emit = [binary / "spec-index", "--emit-flow", app, "package.json", "Catalog.json", "mapping.json", FLOW]
    call(app, *emit)
    return emit


def run(folder, swift, binary, scope=False):
    app = stage(folder, scope)
    project(app, swift, binary)
    for product in ("ParcelReview", "ParcelKit"):
        call(app, *swift, "--product", product)
    dispatch.exercise(app, swift, binary)
    verify_entries(app, scope)
    return app


def verify_entries(app, scope):
    """Join each raw entry to its static declaration, independently of the flow events."""
    ops = app / "operations"
    snapshot = read(ops / "bound/snapshot.json")
    require(snapshot == read(ops / "filtered/snapshot.json"), "Different snapshots between selections")
    for path, stamp in snapshot["sources"].items():
        require(stamp == digest(app / path), f"Stale snapshot: {path}")
    catalog = read(app / "Catalog.json")
    decision, = catalog["sites"]
    owner = catalog["client"]["owner"]
    obligation, = catalog["obligations"]
    require(owner["element"] == "prepare" and not decision["requires"] and not catalog["ports"]
            and owner["port"] == read(HERE / "binding.json")["port"], "Port escaped its binding")
    links = {link["kind"]: link for link in snapshot["links"]}
    key = "scope" if scope else "implements"
    require(len(snapshot["links"]) == 3 and set(links) == {key, "binding", "verifies"}, "Wrong links")
    for kind, address in ((key, decision), ("binding", owner), ("verifies", obligation)):
        link = links[kind]
        require(link["code"] == address["code"] and
                link["reference"] == catalog["namespace"] + "." + address["name"], "Wrong local key")
        if kind != "verifies":
            anchor = address["anchor"]
            require(all(link[name] == anchor[name] for name in ("path", "symbol")), "Wrong Swift anchor")
    expected = [links["scope"], links["binding"]] if scope else [links["binding"]]
    tokens = set()
    summary = {}
    for folder in sorted(ops.iterdir()):
        if not (folder / "request.json").exists():
            continue
        token = uuid.UUID(read(folder / "request.json")["operationID"]).int >> 64
        require(token not in tokens, "Repeated operation prefix")
        tokens.add(token)
        entries = read(folder / "entries.json")
        hits = entries["hits"]
        require(entries["operation"] == token and len(hits) == len(expected), f"Wrong entries for {folder.name}")
        for hit, link in zip(hits, expected):
            source = hit["source"]
            require(hit["operation"] == token and hit["digest"] == digest(app / "Catalog.json")
                    and hit["code"] == link["code"] and Path(source["path"]).resolve() == app / link["path"]
                    and all(source[k] == link[k] for k in ("line", "column", "symbol")), f"Wrong stamp at {folder}")
        if folder.name in ("off", "direct"):
            require(not list((folder / "events").iterdir()), "An entry became a decision")
        summary[folder.name] = [hit["code"] for hit in hits]
    require(len(summary) == 9, "Expected nine instrumented operations")
    write(app / "entries-summary.json", summary)


def controls(app, swift, binary):
    flow = app / FLOW
    original = flow.read_bytes()
    label = app / SOURCE / "Label.swift"
    pristine = label.read_text()
    index = binary / "spec-index"
    emit = [index, "--emit-flow", app, "package.json", "Catalog.json", "mapping.json", FLOW]
    describe(app, swift)
    call(app, *emit)
    require(original == flow.read_bytes(), "Unstable generation")
    try:
        for before, after, message in (
            ("@SpecObject(DispatchSpec.binding)", "", "binding owner"),
            ("@SpecObject(DispatchSpec.binding)", "@SpecObject(DispatchSpec.selection)", "site.anchor mismatch"),
            ("@Implements(DispatchSpec.selection)", "", "linked decision"),
            ("struct Binding:", "public struct Binding:", "internal binding"),
            ("struct Binding:", "package struct Binding:", "internal binding"),
            ("_ chosen: Service", "_ chosen: Mark", "Binding must accept"),
            ("struct Binding: Sendable {", "struct Binding: Sendable { func `callAsFunction`(_ x: Int) -> Int { x }",
             "Binding.callAsFunction"),
            ("", "\ntypealias Alias = Binding\nextension Alias { func callAsFunction(_ x: Int) -> Int { x } }",
             "Binding.callAsFunction"),
            ("", "\nextension Binding { func callAsFunction(_ x: Int) -> Int { x } }", "Binding.callAsFunction"),
            ("", "\nextension Binding { func `callAsFunction`(_ x: Int) -> Int { x } }", "Binding.callAsFunction"),
        ):
            require(not before or pristine.count(before) == 1, f"Missing control target {before}")
            label.write_text(pristine.replace(before, after) if before else pristine + after)
            reject(app, message, *emit)
            if message == "Binding must accept":
                reject(app, message, index, "--client-snapshot", app, "package.json", "Catalog.json")
                reject(app, message, index, "--client-report", app, "package.json", "Catalog.json",
                       "operations/bound/snapshot.json", "operations/bound/tests.xml")
            require(original == flow.read_bytes(), "Failed emission overwrote flow")
        # The second alias and extension live in another member of the target.
        runner = app / SOURCE / "Run.swift"
        original_runner = runner.read_text()
        try:
            label.write_text(pristine + "\ntypealias First = Binding\n")
            runner.write_text(original_runner + "\ntypealias Second = First\n"
                              "extension Second { func callAsFunction(_ x: Int) -> Int { x } }\n")
            reject(app, "Binding.callAsFunction", *emit)
        finally:
            runner.write_text(original_runner)
    finally:
        label.write_text(pristine)

    mapping = read(app / "mapping.json")
    owner = mapping["client"]["bind"]["owner"]
    capability = mapping["client"]["bind"]["port"]["capability"]
    invalid = app / "invalid.json"
    generate = [binary / "spec-catalog", "generate-local", "passport.json", "plan.json", invalid, "Rejected.json"]
    for key, candidate, reason in [
        ("owner", {**owner, "code": mapping["site"]["code"]}, "duplicate"),
        ("owner", {**owner, "element": "absent"}, "binding owner"),
        ("owner", {**owner, "element": mapping["element"]}, "binding owner"),
        ("owner", {**owner, "permissions": ["template.write"]}, "binding element"),
        ("port", {**mapping["client"]["bind"]["port"], "write": True}, "one binding port"),
    ]:
        changed = read(app / "mapping.json")
        changed["client"]["bind"][key] = candidate
        replace(invalid, changed)
        reject(app, reason, *generate)
    broadened = read(app / "mapping.json")
    broadened["ports"] = [broadened["client"]["bind"]["port"]]
    broadened["client"]["requires"] = [capability]
    replace(invalid, broadened)
    reject(app, "one binding port", *generate)
    reject(app, "mapping digest mismatch", *emit[:5], invalid, FLOW)

    call(app, *swift, "--product", "ParcelKit")
    cli = compiler(app, binary, app / "modules")
    call(app, *cli, "-typecheck")
    for flag, reason in [
        ("NO_READER", "missing argument"), ("WRONG_READER", "does not conform"),
        ("FOREIGN", "no member 'transport'"), ("WRITE", "no member 'write'"),
        ("LEAK", "no member 'templates'"), ("INPUT", "no member 'templates'")
    ]:
        reject(app, reason, *cli, "-D", flag, HERE / "Controls.swift", "-typecheck")

    def question(area, origin):
        case = area / "masked"
        (case / "events").mkdir(parents=True)
        write(case / "request.json", request(str(uuid.uuid4()).upper(), digest(producer), origin))
        shutil.copy(app / "operations/masked/order.json", case)
        (area / "inputs").mkdir()
        shutil.copy(origin / "Catalog.json", area)
        shutil.copy(origin / "mapping.json", area / "inputs")
        return case

    producer = binary / "ParcelKit"
    # Re-project declared inputs before publishing any output. Test byte drift
    # with syntactically valid files, then restore the exact revision.
    for file, reason in (("mapping.json", "mapping digest mismatch"), ("plan.json", "Digest mismatch")):
        path = app / file
        data = path.read_bytes()
        try:
            path.write_bytes(data + b" ")
            reject(app, reason, *emit)
            require(flow.read_bytes() == original, "Stale inputs overwrote adapter")
        finally:
            path.write_bytes(data)

    # A type-correct second reader can bypass the supplied port. The independent
    # port witness must see the chosen service even if the printed mark agrees.
    try:
        label.write_text(pristine.replace("using: deps.templates)", "using: OtherTemplates())")
                         + (HERE / "Other.swift").read_text())
        call(app, *swift, "--product", "ParcelKit")
        case = question(app / "wrong-reader", app)
        reject(app, "substitutedReader", producer, "masked", case)
    finally:
        label.write_text(pristine)

    def displayed(fixture):
        file = fixture / "binding.json"
        binding = read(file)
        binding["inputMember"] = "displayed"
        replace(file, binding)

    client = stage(app.parents[2] / "wrong-member", override=displayed)
    project(client, swift, binary)
    call(client, *swift, "--product", "ParcelKit")
    case = question(client / "control", client)
    reject(client, "invalidProjection", producer, "masked", case)
    require([p.name for p in (case / "events").iterdir()] == ["event-1.json"]
            and not (case / "effects.json").exists(), "Unexpected evidence after projection failure")
