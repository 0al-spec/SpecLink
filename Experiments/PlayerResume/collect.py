"""Local producer for the PlayerResume experiment. No production deployment."""
import json
import os
import re
import shutil
import subprocess
import sys
from uuid import uuid4

from passport import verify_passport
from pilot import (
    FLAGS, HERE, NODE, POLICY, POSITION, Path, REVISION, SILENT, TESTS, agreement,
    check_plan, digest, evaluate, expected, inventory_files, matrix, read, request, require,
    selector, unique_object, write
)


def capture(args, env, payload=None):
    with subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE, env=env) as process:
        try:
            output, _ = process.communicate(payload, timeout=900)
        except subprocess.TimeoutExpired as error:
            process.kill()
            raise RuntimeError(f"{args[0]} timed out") from error
        if process.returncode:
            raise RuntimeError(f"{args[0]} exited {process.returncode}")
        return output.decode()


def source_files(here):
    repo = here.parents[1]
    for package in (here, here.parent / "TraceAdapter", repo):
        yield package / "Package.swift"
        yield from (package / "Sources").rglob("*.swift")
    yield from (here / "Tests").rglob("*.swift")
    yield here / "Package.resolved"
    yield here / "passport.json"
    yield repo / NODE
    yield from here.glob("*.py")


def provenance(repo):
    sources = {str(path.relative_to(repo)): digest(path) for path in source_files(HERE)}
    commit = capture(["git", "-C", repo, "rev-parse", "HEAD"], os.environ).strip()
    changes = capture(["git", "-C", repo, "status", "--porcelain", "--untracked-files=all",
                       "--ignored=matching", "--", *sources], os.environ)
    return dict(commit=commit, dirty=bool(changes), sources=sources)


def prepare(root):
    repo = HERE.parents[1]
    verify_passport(repo)
    shutil.copyfile(repo / NODE, root / "candidate.yaml")
    shutil.copyfile(HERE / "passport.json", root / "passport.json")
    history = []
    for name, build, enabled, cases in matrix():
        entries = [dict(case, expected=expected(case), attempt=str(uuid4())) for case in cases]
        history.append(dict(name=name, id=str(uuid4()), build=build, enabled=enabled, cases=entries))
    plan = dict(format=2, node=NODE, run=str(uuid4()), history=history, candidate=REVISION,
                passport=digest(root / "passport.json"), policy=POLICY,
                inventory={POSITION: "/acceptance/0", SILENT: "/acceptance/3"},
                tests=TESTS, flags=FLAGS,
                **provenance(repo))
    write(root / "plan.json", plan)
    return check_plan(root)


def test_binary(products):
    names = ("PlayerResumeTests", "PlayerResumePackageTests")
    bundles = [products / f"{name}.xctest" for name in names if (products / f"{name}.xctest").exists()]
    require(len(bundles) == 1, "expected one PlayerResume XCTest bundle")
    bundle = bundles[0]
    executable = bundle / "Contents" / "MacOS" / bundle.stem
    require(executable.is_file() and executable.resolve().is_relative_to(products.resolve()),
            "missing or external XCTest executable")
    return executable


def build(root, config, plan, label):
    print(f"Swift build and XCTest {label}", file=sys.stderr, flush=True)
    scratch = config.scratch_path / label
    env = dict(os.environ, TMPDIR=str(scratch / "tmp"), CLANG_MODULE_CACHE_PATH=str(scratch / "modules"),
               SWIFTPM_MODULECACHE_OVERRIDE=str(scratch / "modules"))
    (scratch / "tmp").mkdir(exist_ok=True, parents=True)
    args = ["--package-path", HERE, "--scratch-path", scratch, "--cache-path", config.cache_path,
            "--disable-automatic-resolution", "-j", "3", *FLAGS[label]]
    capture(["swift", "build", *args, "--product", "PlayerResume"], env)
    products = Path(capture(["swift", "build", *args, "--show-bin-path"], env).strip())
    products = products.resolve(strict=True)
    require(products.is_relative_to(scratch.resolve()), "unexpected Swift build output")
    executable = products / "PlayerResume"
    require(executable.is_file() and not executable.is_symlink(), "missing or external PlayerResume executable")
    binary = digest(executable)
    output = capture(["swift", "test", *args, "--disable-swift-testing", "--filter", "PlayerResumeTests"], env)
    passed = re.findall(r"Test Case '-\[PlayerResumeTests\.PlayerResumeTests (\w+)\]' passed", output)
    require(sorted(passed) == sorted(plan["tests"]), f"unexpected XCTest selection {passed}")
    require(digest(executable) == binary, "test rebuilt executable with different bytes")
    install = root / label
    install.mkdir()
    shipped = install / "PlayerResume"
    shutil.copy(executable, shipped)
    require(digest(shipped) == binary, "copy changed bytes")
    write(install / "build.json", dict(
        plan=digest(root / "plan.json"), build=label, flags=plan["flags"][label],
        swift=capture(["swift", "--version"], env).strip(),
        artifact=binary, installed=digest(shipped), passed=passed,
        testBundle=digest(test_binary(products))
    ))
    if label == "A":
        capture(["swift", "build", *args, "--product", "ResumeOutcome"], env)
        checker = products / "ResumeOutcome"
        require(checker.is_file() and not checker.is_symlink() and checker.resolve().parent == products,
                "missing or external ResumeOutcome executable")
        shutil.copyfile(checker, root / "ResumeOutcome")
        require(digest(root / "ResumeOutcome") == digest(checker), "ResumeOutcome copy changed bytes")
    return binary, products


def invoke(checker, payload):
    data = capture([checker], os.environ, json.dumps(payload, allow_nan=False).encode())
    try:
        return json.loads(data, object_pairs_hook=unique_object)
    except ValueError as error:
        raise ValueError(f"ResumeOutcome: invalid batch response: {error}") from error


def check_boundaries(checker, reference):
    """Exercise the numeric comparator independently of any live presentation."""
    journal = dict(reference["journal"])
    for key in ("firstError", "laterError", "later"):
        journal.pop(key, None)
    # Only a synthetic Swift frame projection. Never put it in the retained batch.
    position = 42000
    journal["frame"] = dict(slot="first", operation=journal["operation"],
                            media=reference["media"], positionMS=position)
    for offset, outcome in ((-501, "violated"), (-500, "met"), (500, "met"), (501, "violated")):
        probe = dict(reference, journal=journal, expectedMS=position + offset)
        target = dict(attempt=reference["attempt"], operation=journal["operation"], outcome=outcome)
        require(invoke(checker, [probe]) == [target], f"ResumeOutcome: boundary control {offset:+d} ms")


def verify_batch(root, checker, plan, attempts):
    """Run one locally built checker. Its stdin contains no Python findings."""
    payload = [dict(run=plan["run"], activation=activation["id"], build=activation["build"],
                    enabled=activation["enabled"], attempt=case["attempt"], media=case["media"],
                    expectedMS=case["expected"]["ms"], journal=journal)
               for activation, case, _, journal in attempts]
    require(checker.is_file() and not checker.is_symlink() and os.access(checker, os.X_OK),
            "ResumeOutcome product unavailable")
    require(read(root / "plan.json") == plan, "ResumeOutcome: plan changed before comparison")
    binary = digest(root / "ResumeOutcome")
    require(digest(checker) == binary, "ResumeOutcome changed before comparison")
    result = agreement(root, attempts, invoke(checker, payload))
    check_boundaries(checker, payload[0])  # The pinned matrix starts with reference.
    require(digest(checker) == binary, "ResumeOutcome changed while running")
    write(root / "outcomes.json", result)


def collect(config):
    root = config.directory.resolve()
    os.umask(0o077)
    root.mkdir(parents=True)
    plan, _, seen = prepare(root)
    first, host = build(root, config, plan, "A")
    second, _ = build(root, config, plan, "B")
    artifacts = {"A": first, "B": second}
    attempts = []
    require(artifacts["A"] != artifacts["B"], "same artifacts")
    for index, activation in enumerate(plan["history"]):
        label = activation["build"]
        installed = root / label / "PlayerResume"
        directory = root / activation["name"]
        directory.mkdir()
        write(root / "next.json", selector(root, activation, index, artifacts[label]))
        (root / "next.json").replace(root / "active.json")
        shutil.copyfile(root / "active.json", directory / "activation.json")
        for case in activation["cases"]:
            print(f"{activation['name']} / {case['name']}", file=sys.stderr, flush=True)
            selected = read(root / "active.json")
            program = root / selected["build"] / "PlayerResume"
            require(program == installed and digest(program) == selected["artifact"],
                          "channel activation changed")
            payload = request(plan, selected, case)
            # One child per attempt. Keep its session ID and verify uniqueness across activations.
            journal = json.loads(capture([program], os.environ, json.dumps(payload).encode()),
                                 object_pairs_hook=unique_object)
            require("freshProcess" not in journal, "parent owns the launch witness")
            journal["freshProcess"] = True
            row = evaluate(plan, activation, case, journal, seen)
            attempts.append((activation, case, row, journal))
            require(digest(program) == artifacts[label] and
                          selected == read(root / "active.json"), "channel changed while running")
            write(directory / (case["name"] + ".json"), journal)
    verify_batch(root, host / "ResumeOutcome", plan, attempts)
    for key, value in provenance(HERE.parents[1]).items():
        require(plan[key] == value, f"{key} changed while collecting")
    write(root / "seal.json", inventory_files(root))
