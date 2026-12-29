"""Build the real SDK owner and compare its use receipts with the lean DeclaredFlow client."""

import argparse
import json
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import uuid

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
PREVIOUS = ROOT / "Experiments/DeclaredFlow"
sys.path.insert(0, str(PREVIOUS))
SHARED = runpy.run_path(str(PREVIOUS / "check.py"))
sys.path.pop(0)
CLIENT, BASE = SHARED["CLIENT"], SHARED["BASE"]
call, reject, read, write, digest = (SHARED[k] for k in ("call", "reject", "read", "write", "digest"))
require = BASE["require"]
SOURCE = Path("Sources/ParcelKit")
FLOW = SOURCE / "Flow.generated.swift"


def stage(folder, scope=False, override=None):
    tree = folder / "stage"
    fixture = tree / CLIENT
    shutil.copytree(ROOT / CLIENT, fixture, ignore=shutil.ignore_patterns(".*", "__pycache__"))
    shutil.copytree(HERE / "Sources", fixture / "Sources", dirs_exist_ok=True)
    shutil.copy(HERE / "binding.json", fixture)
    call(fixture, "patch", "-p1", "-i", HERE / "fixture.patch")
    (tree / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    (tree / "Examples/Dispatch").symlink_to(ROOT / "Examples/Dispatch", target_is_directory=True)
    if scope:
        label = fixture / SOURCE / "Label.swift"
        label.write_text(label.read_text().replace("@Implements(", "@SpecScope("))
    if override:
        override(fixture)

    variant = folder / "macro"
    variant.mkdir()
    (variant / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    app = variant / CLIENT
    mapping = runpy.run_path(str(fixture / "trial.py"))["prepare"](app)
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


def replace(file, value):
    file.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def describe(app, swift):
    command = ["swift", "package", *swift[2:], "describe", "--type", "json"]
    (app / "package.json").write_bytes(subprocess.check_output(command, cwd=app))


def project(app, swift, binary):
    tool = binary / "spec-catalog"
    call(app, tool, "generate-local", "passport.json", "plan.json", "mapping.json", "Catalog.json")
    call(app, tool, "emit-swift", "Catalog.json", SOURCE / "Catalog.generated.swift")
    describe(app, swift)
    emit = [binary / "spec-index", "--emit-flow", app, "package.json", "Catalog.json", "mapping.json", FLOW]
    call(app, *emit)
    return emit


def run(folder, swift, binary, scope=False):
    app = stage(folder, scope)
    project(app, swift, binary)
    for product in ("ParcelReview", "ParcelKit"):
        call(app, *swift, "--product", product)
    operations = app / "operations"
    operations.mkdir()
    SHARED["selected_tests"](app, swift, binary)
    BASE["exercise"](app, binary)
    BASE["check_test_reports"](operations)
    shutil.copy2(binary / "ParcelKit", folder / "ParcelKit")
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


def build_tools(work, swift):
    tools = work / "tools"
    tools.mkdir(parents=True)
    (tools / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    package = tools / "Examples/RouteObservation"
    package.mkdir(parents=True)
    shutil.copy(ROOT / "Examples/RouteObservation/Package.swift", package)
    shutil.copytree(ROOT / "Examples/RouteObservation/Sources", package / "Sources")
    shutil.copy(ROOT / "Developer/Package.resolved", package)
    for name in ("spec-catalog", "spec-index"):
        call(package, *swift, "--product", name)
    return Path(subprocess.check_output([*swift, "--show-bin-path"], cwd=package, text=True).strip())


def check(work, scratch, cache, only=False, lean=None):
    swift = ["swift", "build", "--scratch-path", scratch, "--cache-path", cache,
             "--disable-experimental-prebuilts", "--force-resolved-versions", "-j", "4"]
    binary = build_tools(work, swift)
    app = run(work / "implements", swift, binary)
    verify_entries(app, False)
    if lean:
        compare(work / "implements", lean)
    if only:
        return
    other = run(work / "scope", swift, binary, scope=True)
    verify_entries(other, True)
    compare(work / "scope", work / "implements/macro")
    controls(app, swift, binary)
    call(app, *swift, "--product", "ParcelKit")


def compare(folder, reference):
    (folder / "baseline").symlink_to(reference, target_is_directory=True)
    SHARED["REFERENCE"]["compare"](folder)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    parser.add_argument("--scratch-path", required=True, type=Path)
    parser.add_argument("--cache-path", required=True, type=Path)
    parser.add_argument("--implements-only", action="store_true", help="Build and verify the primary variant only")
    parser.add_argument("--lean", type=Path, help="Optional previous lean/macro directory")
    args = parser.parse_args()
    paths = [p.resolve() for p in (args.work, args.scratch_path, args.cache_path)]
    require(not any(p.is_relative_to(ROOT) for p in paths), "Use external build paths")
    require(not paths[0].exists() and not paths[1].exists(), "Choose fresh output and scratch directories")
    check(*paths, only=args.implements_only, lean=args.lean and args.lean.resolve())


def compiler(app, binary, cache):
    # Reuse the previous Debug frontend flags with just the SDK plugin on this client.
    flags = SHARED["compiler"](app, binary, cache)
    i = flags.index("-load-plugin-executable")
    require("SpecLinkMacros#" in flags[i + 1] and flags[i + 2] == "-load-plugin-executable",
            "Changed client compiler arguments")
    return flags[:i + 2] + flags[i + 4:]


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
        write(case / "request.json", BASE["request"](str(uuid.uuid4()).upper(), digest(producer), origin))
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


if __name__ == "__main__":
    main()
