"""Compare the unchanged M10 client with opt-in compiler peers in two staged apps."""

import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
CLIENT = Path("Examples/BoundDispatch")
FIXTURES = ("RouteObservation", "Dispatch", "BoundDispatch")


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def run(*args, cwd):
    subprocess.run(args, cwd=cwd, check=True)


def read(path):
    return json.loads(path.read_bytes())


def reject(reason, *args, cwd):
    probe = subprocess.run(args, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    require(probe.returncode and reason in probe.stdout, f"Expected {reason}\n{probe.stdout[-1200:]}")
    print("Rejected", reason)


def enable_manifest(path):
    text = path.read_text()
    for original, inserted in [
        ('path: "../../Developer")]', 'path: "../../Developer"),\n                   '
                                     '.package(name: "Trial", path: "../../Experiments/FlowAliases")]'),
        ('.product(name: "SpecLink", package: "Tools")', '.product(name: "SpecLink", package: "Tools"),\n'
                                                      '            .product(name: "TrialSurface", package: "Trial")'),
    ]:
        require(text.count(original) == 1, "Unexpected client manifest")
        text = text.replace(original, inserted)
    path.write_text(text)


def copy_fixture(root):
    (root / "Tools").mkdir(parents=True)
    (root / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    for name in FIXTURES:
        shutil.copytree(ROOT / "Examples" / name, root / "Examples" / name,
                        ignore=shutil.ignore_patterns(".*", "__pycache__", "Toolchain"))
    shutil.copyfile(ROOT / "Tools/check-flow.py", root / "Tools/check-flow.py")
    return root / CLIENT


def stage(work, paths):
    root = work / "staged"
    app = copy_fixture(root)
    # Tools/check-flow.py materializes each client in the separate work/variant tree.
    package = work / "macro" / "Experiments" / HERE.name
    shutil.copytree(HERE / "Sources", package / "Sources")
    shutil.copyfile(HERE / "Package.swift", package / "Package.swift")
    shutil.copyfile(ROOT / "Developer/Package.resolved", package / "Package.resolved")
    build = ["swift", "build", "--package-path", package, "--scratch-path", paths["index"],
             "--cache-path", paths["cache"], "--disable-experimental-prebuilts", "-j", "4"]
    run(*build, "--product", "role-index", cwd=root)
    executable = Path(subprocess.check_output([*build, "--show-bin-path"], cwd=root, text=True).strip()) / "role-index"

    # Resolve the exact three roles from the same local declarations used by Dispatch.
    # The full trial will re-pin the staged source revision and validate every Swift anchor.
    catalog = work / "roles.json"
    run(paths["binary"] / "spec-catalog", "generate-local", "passport.json", "plan.json",
        "mapping.json", catalog, cwd=root / "Examples/Dispatch")
    role = read(catalog)["client"]["consumer"]["anchor"]
    source = app / role["path"]
    text = source.read_text()
    # Delete whole alias lines by left-hand name. Their right-hand sides never enter the index.
    original = text.splitlines(keepends=True)
    clean = "".join(line for line in original if not line.startswith("typealias Flow"))
    require(len(original) - len(clean.splitlines()) == 3, "Expected exactly three baseline aliases")
    source.write_text(clean)
    (work / "author.swift").write_text(clean)
    enable_manifest(app / "Package.swift")
    # Include each attached peer in its own declaration when moving the consumer in this trial.
    # All commands, rejection messages and report assertions remain unchanged.
    tests = app / "trial.py"
    stop = 'original.index("func ' + read(catalog)["client"]["output"]["anchor"]["symbol"] + '")'
    start = 'original.index("func ' + role["symbol"] + '")'
    fixture = tests.read_text()
    require(fixture.count(start) == fixture.count(stop) == 1, "Changed declaration relocation probe")
    tests.write_text(fixture.replace(start, 'original.index("@TrialConsumer")')
                     .replace(stop, 'original.index("@TrialOutput")'))

    symbol = role["symbol"]
    source.write_text(clean + f"\nfunc {symbol}() {{}}\n")
    reject(f"consumer {role['path']}:{symbol}", executable, catalog, app, work / "ambiguous.txt",
           work / "ambiguous.swift", cwd=root)
    source.write_text(wrong_signature(clean, symbol))
    reject(f"unary function at consumer {role['path']}:{symbol}", executable, catalog, app, work / "wrong.txt",
           work / "wrong.swift", cwd=root)
    source.write_text(clean)
    control = work / "syntax-only.txt"
    marked = work / "annotated.swift"
    run(executable, catalog, app, control, marked, cwd=root)
    require(source.read_text() == clean and "typealias Flow" not in marked.read_text(),
            "The compiler branch needs the unmodified, alias-free source")
    shutil.copyfile(marked, source)
    print("SwiftSyntax control", control.read_text(), sep="\n", flush=True)

    # Replace the domain spellings from the alias-free Swift declarations. The expected
    # boundary table below is a test oracle. Neither generator reads it.
    isolated = work / "renamed" / role["path"]
    isolated.parent.mkdir(parents=True)
    def check_aliases(declarations, code):
        aliases = dict(re.findall(r"^typealias (\w+) = (\w+)$", declarations.read_text(), re.MULTILINE))
        expected = {}
        for kind, alias in [("decision", "FlowDecision"), ("consumer", "FlowInput"), ("output", "FlowOutput")]:
            name = read(catalog)["client"][kind]["anchor"]["symbol"]
            signature = re.search(r"func " + re.escape(name) + r"\(_ \w+: (\w+)\) -> (\w+)", code)
            require(signature, f"Unsupported control signature at {kind} {role['path']}:{name}")
            expected[alias] = signature.group(1 if kind == "consumer" else 2)
        require(aliases == expected and len(aliases) == 3, f"Wrong syntax control {aliases} vs {expected}")
        return expected.values()

    names = check_aliases(control, clean)
    replacements = {name: f"Renamed{i}" for i, name in enumerate(names)}
    require(len(replacements) == 3, "Expected three different nominal spellings")
    isolated.write_text(rename_types(clean, replacements))
    renamed = work / "renamed.txt"
    run(executable, catalog, work / "renamed", renamed, work / "annotated-renamed.swift", cwd=root)
    check_aliases(renamed, isolated.read_text())
    (work / "spellings.json").write_text(json.dumps(replacements, indent=2) + "\n")
    direct = copy_fixture(work / "syntax-stage")
    (direct / role["path"]).write_text(clean)
    shutil.copyfile(control, (direct / role["path"]).with_name("FlowAliases.generated.swift"))
    return root


def compare(work):
    ids, revisions = set(), set()

    def summary(name):
        operations = work / name / CLIENT / "operations"
        matrix = {}
        revision = read(operations / "inputs/source-lock.json")["revision"]
        require(revision not in revisions, "Two clients shared a source-lock identity")
        revisions.add(revision)
        for case in sorted(operations.iterdir()):
            if (case / "request.json").exists():
                question = read(case / "request.json")
                require(question["operationID"] not in ids, "Operation ID replayed across cases")
                ids.add(question["operationID"])
            if (case / "use.json").exists():
                use = read(case / "use.json")
                identities = [(event["sequence"], event["element"], event["probe"]) for event in use["events"]]
                files = {path.name: read(path) for path in (case / "effects.json", case / "handoff.json",
                                                           case / "order.json")
                         if path.exists()}
                if (case / "label.json").exists():
                    label = read(case / "label.json")
                    files["label"] = {k: v for k, v in label.items() if k != "catalogDigest"}
                matrix[case.name] = {"summary": {key: use[key] for key in ("status", "findings", "matches",
                                                                         "admission", "mode")},
                                     "events": identities, **files}
            elif (case / "report.json").exists():
                report = read(case / "report.json")
                matrix[case.name] = {key: report[key] for key in ("admission", "findings")}
            elif (case / "refusal.json").exists():
                report = read(case / "refusal.json")
                matrix[case.name] = (report["outcome"], report["failure"], report["effects"])
        return matrix
    baseline = summary("baseline")
    require(len(baseline) == 11, "Expected nine operations and two test selections")
    for variant in ("macro", "syntax"):
        actual = summary(variant)
        require(baseline == actual, f"{variant} differs in {[k for k in baseline if baseline[k] != actual.get(k)]}")
    require(len(ids) == 27, "Expected nine independent operation IDs per variant")
    (work / "comparison.json").write_text(json.dumps(baseline, indent=2, sort_keys=True) + "\n")
    print("Three matching matrices. All three trials rejected the false projection.")


def wrong_signature(text, symbol):
    # The original call still type-checks with this extra defaulted parameter.
    altered, count = re.subn(r"(func " + re.escape(symbol) + r"\([^)]*)\)", r"\1, extra: Bool = false)", text)
    require(count == 1, "Expected one unary function in the control")
    return altered


def rename_types(text, replacements):
    return re.sub(r"\b\w+\b", lambda m: replacements.get(m[0], m[0]), text)


def signature_control(work, flags):
    app = work / "macro" / CLIENT
    anchor = read(app / "Catalog.json")["client"]["consumer"]["anchor"]
    source = app / anchor["path"]
    original = source.read_text()
    print("Compiler control", anchor["path"], anchor["symbol"], flush=True)
    altered = wrong_signature(original, anchor["symbol"])
    inputs = {path: path.read_text() for path in source.parent.glob("*.swift")
              if not path.name.endswith(".generated.swift")}
    replacements = read(work / "spellings.json")
    try:
        for path, text in inputs.items():
            path.write_text(rename_types(text, replacements))
        require(source.read_text() == (work / "annotated-renamed.swift").read_text(),
                "Compiler probe and syntax probe signatures diverged")
        run("swift", "build", *flags, "--product", "ParcelKit", cwd=app)
        print("Compiler peers built with renamed nominal types", flush=True)
        for path, text in inputs.items():
            path.write_text(text)
        source.write_text(altered)
        reject("TrialConsumer requires a synchronous unary function", "swift", "build", *flags,
               "--product", "ParcelKit", cwd=app)
    finally:
        for path, text in inputs.items():
            path.write_text(text)
    run("swift", "build", *flags, "--product", "ParcelKit", cwd=app)


def check(work, scratch, cache):
    flags = ["--scratch-path", scratch, "--cache-path", cache]
    build = ["swift", "build", *flags, "--disable-experimental-prebuilts", "--force-resolved-versions", "-j", "4"]

    def flow(root, label):
        run(sys.executable, "-B", root / "Tools/check-flow.py", work / label, *flags, cwd=root)

    flow(ROOT, "baseline")
    binary = Path(subprocess.check_output([*build, "--show-bin-path"],
                                         cwd=work / "baseline/Examples/RouteObservation", text=True).strip())
    trial = stage(work, {"binary": binary, "index": scratch / "trial-index", "cache": cache})
    flow(trial, "macro")
    signature_control(work, build[2:])
    flow(work / "syntax-stage", "syntax")
    compare(work)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    parser.add_argument("--scratch-path", type=Path)
    parser.add_argument("--cache-path", type=Path)
    args = parser.parse_args()
    label = ROOT / CLIENT / "Sources/ParcelKit/Label.swift"
    if "typealias FlowDecision" not in label.read_text():
        parser.error("This historical comparison requires the client from #55. See Experiments/FlowAliases/README.md "
                     "for the pinned archive, or run python3 -B Tools/check-flow.py with a fresh directory.")
    work = args.work.resolve()
    for name in FIXTURES:
        if work.is_relative_to((ROOT / "Examples" / name).resolve()):
            parser.error("Choose a work directory outside the client fixtures")
    work.mkdir(parents=True)
    check(work, (args.scratch_path or work / "swiftpm").resolve(), (args.cache_path or work / "cache").resolve())
