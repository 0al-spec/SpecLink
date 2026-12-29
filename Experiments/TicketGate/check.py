"""Exercise the TicketGate role declarations with the local SpecLink tools."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
from xml.etree import ElementTree

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
KIT = Path("Sources/GateKit")
LABEL = KIT / "TicketGate.swift"
FLOW = KIT / "Flow.generated.swift"
CONSUMES = r"@Consumes(GateSpec.consumerRole, input: \GateCommand.access)"
PRODUCES = "@Produces(GateSpec.outputRole)"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read(file):
    return json.loads(file.read_bytes())


def write(file, value):
    file.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def digest(path):
    return "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest()


def change(text, old, new):
    require(text.count(old) == 1, "Expected one mutation target: " + old)
    return text.replace(old, new)


def pin(app, symbol=None, member=None):
    passport, plan, mapping = (read(HERE / file) for file in ("passport.json", "plan.json", "mapping.json"))
    if member:
        mapping["client"]["bind"]["inputMember"] = member
    inputs = ["Package.swift", "Package.resolved", str(LABEL), str(KIT / "GateDemo.swift"),
              "Tests/GateChecks/GateTests.swift"]
    files = {name: digest(app / name) for name in inputs}
    # A fixture identifier over non-generated inputs, separate from the SDK commit.
    scope = dict(files=files, bind=mapping["client"]["bind"])
    revision = hashlib.sha256(json.dumps(scope, sort_keys=True).encode()).hexdigest()[:40]
    write(app / "source-lock.json", dict(revision=revision, **scope))
    for element in passport["spec"]["implementation"]["elements"]:
        anchor, = element["anchors"]
        anchor["revision"] = revision
        if symbol and element["id"] == "state":
            anchor["symbol"] = symbol
    write(app / "passport.json", passport)
    plan["passport_digest"] = digest(app / "passport.json")
    write(app / "plan.json", plan)
    mapping["client"].update(revision=revision, planDigest=digest(app / "plan.json"))
    write(app / "mapping.json", mapping)
    if (app / LABEL).read_bytes() == (HERE / LABEL).read_bytes() and not symbol and not member:
        for file in ("passport.json", "plan.json", "mapping.json"):
            require(digest(HERE / file) == digest(app / file), "Refresh checked-in full client: " + file)


def run(app, *command, reject=None):
    result = subprocess.run(command, cwd=app, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if reject:
        require(result.returncode != 0 and reject in result.stderr + result.stdout,
                f"{app}: expected {reject}\n{result.stdout[-750:]}\n{result.stderr[-750:]}")
    elif result.returncode != 0:
        raise RuntimeError(f"{app}: {command}\n{result.stdout[-1800:]}\n{result.stderr[-1800:]}")
    return result.stdout


def build_tools(work, flags):
    tools = work / "tools"
    tools.mkdir()
    (tools / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    package = tools / "Examples/RouteObservation"
    shutil.copytree(ROOT / "Examples/RouteObservation", package)
    shutil.copy(ROOT / "Developer/Package.resolved", package)
    for product in ("spec-catalog", "spec-index"):
        run(package, "swift", "build", *flags, "--product", product)
    return Path(run(package, "swift", "build", *flags, "--show-bin-path").strip())


def stage(folder, source, flags):
    folder.mkdir()
    (folder / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    app = folder / "Experiments/TicketGate"
    for name in ("Package.swift", "Package.resolved", KIT / "GateDemo.swift", "Tests/GateChecks/GateTests.swift"):
        (app / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(HERE / name, app / name)
    (app / LABEL).write_text(source)
    describe(app, flags)
    return app


def describe(app, flags):
    description = run(app, "swift", "package", *flags, "describe", "--type", "json")
    (app / "package.json").write_text(description)


def project(app, tools, **changes):
    pin(app, **changes)
    catalog = tools / "spec-catalog"
    run(app, catalog, "generate-local", "passport.json", "plan.json", "mapping.json", "Catalog.json")
    run(app, catalog, "emit-swift", "Catalog.json", KIT / "Catalog.generated.swift")
    require(read(app / "Catalog.json")["client"]["mappingDigest"] == digest(app / "mapping.json"), "Stale mapping")


def index(app, tools, action, *arguments, reject=None):
    return run(app, tools / "spec-index", action, app, "package.json", "Catalog.json", *arguments, reject=reject)


def expected_roles(source, markers):
    rows = []
    for marker, role, symbol, element, argument, result in (
        (CONSUMES, "consumer", "driveGate", "drive", "GateCommand", "GateMotion"),
        (PRODUCES, "output", "resultingState", "state", "GateMotion", "GateState")
    ):
        if marker in markers:
            line, = [i for i, text in enumerate(source.splitlines(), 1) if text.startswith(f"func {symbol}(")]
            row = dict(role=role, reference=f"GateSpec.{role}Role", element=element, path=str(LABEL), symbol=symbol,
                       line=line, column=1, inputType=argument, resultType=result)
            if role == "consumer":
                row["inputMember"] = "access"
            rows.append(row)
    return rows


def test(app, tools, flags, name, target, status):
    folder = app / name
    folder.mkdir()
    snapshot = folder / "snapshot.json"
    xml = folder / "tests.xml"
    describe(app, flags)
    snapshot.write_text(index(app, tools, "--client-snapshot"))
    args = ["swift", "test", *flags, "--disable-xctest", "--filter", target, "--xunit-output", xml]
    run(app, *args, reject=target if status == "failed" else None)
    nodes = ElementTree.parse(xml).findall(".//testcase")
    case, = nodes
    require(case.get("classname") == "GateChecks" and case.get("name") == target + "()"
            and bool(case.findall("failure")) == (status == "failed"), "Unexpected Swift Testing selection")
    describe(app, flags)
    report = folder / "report.json"
    report.write_text(index(app, tools, "--client-report", snapshot, xml))
    result = read(report)
    require(result["admission"] == "not_evaluated" and result["sourceDigest"] == digest(snapshot)
            and result["xunitDigest"] == digest(xml) and result["identity"]["catalogDigest"] == digest(app / "Catalog.json")
            and result["findings"] == [dict(criterion="ticket-expiry", obligation="GateSpec.expiry",
                                           test="GateChecks.closesAtExpiry()", status=status)], f"Wrong evidence in {folder}")
    return read(snapshot)


def verify(app, snapshot, markers):
    links = {item["kind"]: item for item in snapshot["links"]}
    require(len(snapshot["links"]) == 3 and set(links) == {"implements", "binding", "verifies"}, "Wrong sites")
    for kind, code, key, name in (("implements", 11, "access", "decideAccess"),
                                  ("binding", 29, "prepare", "PrepareGate.callAsFunction"),
                                  ("verifies", 18, "expiry", "closesAtExpiry")):
        link = links[kind]
        require(link["code"] == code and link["symbol"] == name and link["reference"] == "GateSpec." + key,
                f"Wrong link for {kind}")
    lock = read(app / "source-lock.json")
    for files in (lock["files"], snapshot["sources"]):
        for path, pin in files.items():
            require(digest(app / path) == pin, "Source drift: " + path)
    mapping = read(app / "mapping.json")["client"]
    require(mapping["bind"] == lock["bind"] and mapping["revision"] == lock["revision"]
            and mapping["planDigest"] == digest(app / "plan.json")
            and read(app / "plan.json")["passport_digest"] == digest(app / "passport.json"), "Stale local pins")
    roles = expected_roles((app / LABEL).read_text(), markers)
    require(snapshot.get("explicitRoles") == (roles or None), f"Unexpected roles: {snapshot.get('explicitRoles')}")
    require(snapshot["catalogDigest"] == digest(app / "Catalog.json")
            and snapshot["packageDigest"] == digest(app / "package.json"), "Stale snapshot")


def exercise(app, tools, flags):
    index(app, tools, "--emit-flow", "mapping.json", FLOW)
    run(app, "swift", "build", *flags, "--product", "GateKit")
    executable = Path(run(app, "swift", "build", *flags, "--show-bin-path").strip()) / "GateKit"
    observed = run(app, executable)
    (app / "observations.txt").write_text(observed)
    require(observed.splitlines() == ["99 open [2, 2, 20] prepare 29", "100 closed [1, 1, 10] prepare 29",
                                      "101 closed [1, 1, 10] prepare 29"], "Ticket boundary changed")
    return observed


def controls(work, tools, flags, both):
    marked = (HERE / LABEL).read_text()
    plain = variant(())
    # Both alternatives are valid Swift with the same types. Rebind the inputs, not a stale catalog.
    for case, marker, declaration, changes, reason in (
        ("member", CONSUMES, "\nextension GateCommand { var alternate: Access { access } }\n",
         {"member": "alternate"}, "expected direct input"),
        ("symbol", PRODUCES, "\nfunc otherState(_ motion: GateMotion) -> GateState { resultingState(motion) }\n",
         {"symbol": "otherState"}, f"expected {LABEL}:otherState")
    ):
        app = stage(work / (case + "-plain"), plain + declaration, flags)
        project(app, tools, **changes)
        exercise(app, tools, flags)
        expected = "_value.`alternate`" if case == "member" else "= `otherState`"
        require(expected in (app / FLOW).read_text(), f"Lost {case} rebind")
        app = stage(work / (case + "-explicit"), variant((marker,)) + declaration, flags)
        project(app, tools, **changes)
        index(app, tools, "--emit-flow", "mapping.json", FLOW, reject=reason)
        print(f"{case}: plain ran, {marker} rejected rebind", flush=True)

    # After successful generation, capture and report must recheck the source before generic drift.
    baseline = (both / FLOW).read_bytes()
    for number, (before, after, reason) in enumerate((
        ("GateSpec.consumerRole", "OtherSpec.consumerRole", "expected GateSpec.consumerRole"),
        ("GateSpec.consumerRole", "GateSpec.decisionRole", "expected GateSpec.consumerRole"),
        ("GateSpec.outputRole", "GateSpec.consumerRole", "expected GateSpec.outputRole"),
        (r"\GateCommand.access", r"\Ticket.access", "expected direct input"),
        (CONSUMES, CONSUMES + "\n" + CONSUMES, "duplicate @Consumes"),
        (PRODUCES, PRODUCES + "\n" + PRODUCES, "duplicate @Produces"),
        (PRODUCES, PRODUCES + "\nfunc extra(_ motion: GateMotion) -> GateState { .closed }", f"expected {LABEL}:resultingState"),
    ), 1):
        app = stage(work / f"invalid-{number}", change(marked, before, after), flags)
        project(app, tools)
        index(app, tools, "--emit-flow", "mapping.json", FLOW, reject=reason)
        require(not (app / FLOW).exists(), "Generated a rejected adapter")
        (both / LABEL).write_text(change(marked, before, after))
        try:
            index(both, tools, "--emit-flow", "mapping.json", FLOW, reject=reason)
            index(both, tools, "--client-snapshot", reject=reason)
            index(both, tools, "--client-report", "bound/snapshot.json", "bound/tests.xml", reject=reason)
            require((both / FLOW).read_bytes() == baseline, "Changed flow after rejection")
        finally:
            (both / LABEL).write_text(marked)
        print("Rejected", reason, flush=True)

    qualified = marked.replace("@Consumes(", "@SpecLink.Consumes(").replace("@Produces(", "@SpecLink.Produces(")
    app = stage(work / "qualified", qualified, flags)
    project(app, tools)
    index(app, tools, "--emit-flow", "mapping.json", FLOW)
    run(app, "swift", "build", *flags, "--product", "GateKit")
    describe(app, flags)
    verify(app, json.loads(index(app, tools, "--client-snapshot")), (CONSUMES, PRODUCES))

    # The declarations still agree. Swift Testing independently detects the broken rule.
    changed = change(marked, "motion == .unlock ? .open : .closed", ".open")
    app = stage(work / "wrong-body", changed, flags)
    project(app, tools)
    index(app, tools, "--emit-flow", "mapping.json", FLOW)
    snapshot = test(app, tools, flags, "bound", "closesAtExpiry", "failed")
    verify(app, snapshot, (CONSUMES, PRODUCES))
    print("Wrong body: declarations resolved, closesAtExpiry failed", flush=True)


def variant(markers):
    source = (HERE / LABEL).read_text()
    for declaration in (CONSUMES, PRODUCES):
        if declaration not in markers:
            source = change(source, declaration + "\n", "")
    return source


def check(work, flags):
    work.mkdir(parents=True)
    tools = build_tools(work, flags)
    baseline = None
    for name, markers in [("plain", ()), ("consumes", (CONSUMES,)), ("produces", (PRODUCES,)),
                          ("both", (CONSUMES, PRODUCES))]:
        print(name, flush=True)
        app = stage(work / name, variant(markers), flags)
        project(app, tools)
        observed = exercise(app, tools, flags)
        # The catalog embeds the revision, which changes when the markers change.
        adapter = (app / FLOW).read_bytes()
        pin = digest(app / "Catalog.json").encode()
        require(adapter.count(pin) == 1 and b'catalogDigest == "' + pin + b'"' in adapter, "Wrong adapter pin")
        comparison = (observed, adapter.replace(pin, b"CATALOG", 1))
        baseline = baseline or comparison
        require(comparison == baseline, "Different behavior or adapter in " + name)
        bound = test(app, tools, flags, "bound", "closesAtExpiry", "passed")
        filtered = test(app, tools, flags, "filtered", "opensBeforeExpiry", "no_result")
        require(bound == filtered, "Snapshot changed with selection")
        verify(app, bound, markers)
        print(observed, end="", flush=True)
    controls(work, tools, flags, app)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    parser.add_argument("--scratch-path", type=Path, required=True)
    parser.add_argument("--cache-path", type=Path, required=True)
    args = parser.parse_args()
    work, scratch, cache = [p.resolve() for p in (args.work, args.scratch_path, args.cache_path)]
    require(not any(p.is_relative_to(ROOT) for p in (work, scratch, cache)), "Use external directories")
    require(not work.exists() and not scratch.exists(), "Choose new work and scratch directories")
    flags = ["--scratch-path", scratch, "--cache-path", cache, "--disable-experimental-prebuilts",
             "--force-resolved-versions", "-j", "4"]
    check(work, flags)


if __name__ == "__main__":
    main()
