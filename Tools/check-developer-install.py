"""Add development tools to an existing SwiftPM application with one shared runtime."""

import argparse
import json
import os
import runpy
from pathlib import Path
import shutil
import subprocess
import sys
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[1]
LANE = ROOT / "Examples/Lane"
FIXTURE = LANE / "Adoption"
RUNTIME = "https://github.com/0al-spec/SpecLink.git"
SANDBOX = ("/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)") \
    if sys.platform == "darwin" and Path("/usr/bin/sandbox-exec").is_file() else ()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read(path):
    return json.loads(path.read_bytes())


def select_manifest(app, selection):
    shutil.copyfile(FIXTURE / f"{selection}.swift.in", app / "Package.swift")
    shutil.copyfile(FIXTURE / f"{selection}.resolved", app / "Package.resolved")


def stage_client(app):
    for module in ("LaneKit", "Visit"):
        (app / "Sources" / module).mkdir(parents=True)
    shutil.copyfile(LANE / "Sources/LaneKit/Policy.swift", app / "Sources/LaneKit/Policy.swift")
    shutil.copyfile(FIXTURE / "Visit.swift", app / "Sources/Visit/Visit.swift")
    select_manifest(app, "Runtime")


def add_tools(app):
    # Keep the application sources. Install only the optional package and its authored inputs.
    select_manifest(app, "Developer")
    shutil.copyfile(LANE / "Sources/LaneKit/Lane.swift", app / "Sources/LaneKit/Lane.swift")
    reader = app / "Sources/PromptReader"
    reader.mkdir()
    shutil.copyfile(FIXTURE / "PromptReader.swift", reader / "PromptReader.swift")
    shutil.copytree(LANE / "Tests", app / "Tests")
    for name in ("Catalog", "mapping", "passport", "plan"):
        shutil.copyfile(LANE / f"{name}.json", app / f"{name}.json")
    toolchain = app / "Toolchain"
    developer = toolchain / "Developer"
    developer.mkdir(parents=True)
    for name in ("Package.swift", "Package.resolved"):
        shutil.copyfile(ROOT / "Developer" / name, developer / name)
    for name in ("LICENSE", "THIRD-PARTY-NOTICES.md"):
        shutil.copyfile(ROOT / name, toolchain / name)
    for name in ("Sources", "Plugins"):
        require(os.readlink(ROOT / "Developer" / name) == "../" + name, "Unexpected developer link")
        shutil.copytree(ROOT / name, toolchain / name)
        (developer / name).symlink_to("../" + name, target_is_directory=True)
    return developer


def check_graph(graph, pin, expanded):
    direct = {item["identity"]: item for item in graph["dependencies"]}
    require(len(direct) == len(graph["dependencies"]) and
            set(direct) == ({"speclink", "developer"} if expanded else {"speclink"}),
            "Unexpected direct dependencies")
    runtime = direct["speclink"]
    require(runtime["url"] == RUNTIME and not runtime["dependencies"], "Expected the minimal Git runtime")
    checkout = Path(runtime["path"])
    actual = subprocess.check_output(["git", "-C", checkout, "rev-parse", "HEAD"], text=True).strip()
    require(pin["identity"] == "speclink" and pin["kind"] == "remoteSourceControl"
            and pin["location"] == RUNTIME and actual == pin["state"]["revision"], "The runtime changed")
    if expanded:
        children = {item["identity"]: item for item in direct["developer"]["dependencies"]}
        require(len(children) == len(direct["developer"]["dependencies"]) and
                set(children) == {"swift-syntax", "swift-crypto", "yams", "speclink", "featurepassport"}
                and children["speclink"] == runtime, "Tools and application must share a runtime")
    return checkout


def check_prompt_reader(executable, work, env):
    """Generate a synthetic refusal. Only the standalone Swift client evaluates the files."""
    capture_api = runpy.run_path(str(ROOT / "Experiments/SupervisorPrompt/capture_use.py"))
    capture = capture_api["Capture"](work / "synthetic", "a7531de82c0fd30160fd0c08c6c3cb76497c21b1", "1" * 64)
    task = {"id": "SG-SPEC-9001", "title": "Prepare a receipt", "goal": "List the returned items."}
    capture_api["save"](capture.root / "task.json", task)
    decision = {name + "_sha256": "1" * 64 for name in ("state", "snapshot", "policy", "binary")}
    operation = capture.start("refusal", decision, task["id"])
    operation.selection(dict(decision, observation={"selected_id": task["id"]}))
    operation.render(SimpleNamespace(id=task["id"]))
    operation.finish((2, "", "Dry-run selection failed: stale_preview\n"), "2" * 64)
    design = ROOT / "Design/DecisionUse"
    files = operation.root

    def review(output, *options):
        return subprocess.run([
            *SANDBOX, executable, *options, design / "supervisor-passport.json", design / "supervisor-plan.json",
            capture.root / "environment.json", capture.root / "task.json", files / "request.json",
            files / "terminal.json", output, *(files / f"event-{i}.json" for i in range(1, 4))
        ], cwd=work, env=env, capture_output=True, check=False)

    results = {}
    for label, path, status, reason, action in [
        ("empty", files / "stdout", "stale", "stale_refusal", "refresh-preview"),
        ("missing", files / "absent", "missing_evidence", "missing_file", "recover-evidence"),
        ("leak", files / "request.json", "inconsistent", "leaked_output", "investigate-contradiction"),
    ]:
        run = review(path)
        require(run.returncode == 0 and not run.stderr, f"Reader failed on {label}")
        report = json.loads(run.stdout)
        require(report["status"] == status and report["admission"] == "not_evaluated"
                and reason in [item["reason"] for item in report["findings"]], f"Wrong {label} verdict")
        expected = ["terminal.json"] + ([] if label == "missing" else ["stdout"])
        require([item["name"] for item in report["artifacts"]] == expected, f"Wrong {label} artifacts")
        (work / f"{label}.json").write_bytes(run.stdout)
        advice = review(path, "--next-action")
        require(advice.returncode == 0 and not advice.stderr and advice.stdout == (action + "\n").encode(),
                f"Wrong {label} response")
        results[label] = status
    failed = review(files)  # A directory is present but cannot be read as stdout.
    require(failed.returncode == 1 and not failed.stdout and failed.stderr, "Read failure produced a verdict")
    failed = review(files, "--next-action")
    require(failed.returncode == 1 and not failed.stdout and failed.stderr, "Read failure produced advice")
    results["directory"] = "read_error"
    return results


def trial(work, swift):
    app = work / "Lane"
    stage_client(app)
    env = dict(os.environ)
    env.update(GIT_TERMINAL_PROMPT="0", CLANG_MODULE_CACHE_PATH=str(work / "clang"),
               SWIFT_MODULECACHE_PATH=str(work / "modules"))
    for name in ("SPECLINK_CHECKOUT", "SWIFTPM_BUILD", "SWIFTPM_CACHE"):
        env.pop(name, None)

    def run(*args, cwd=app):
        return subprocess.run(args, cwd=cwd, env=env, check=True, stdout=subprocess.PIPE).stdout

    def spm(directory, action, *args):
        scratch = work / ("app-build" if directory == app else "tools-build")
        return run(swift, action, "--scratch-path", scratch, "--cache-path", work / "cache",
                   "--force-resolved-versions", *args, cwd=directory)

    def resolve(directory, label):
        data = spm(directory, "package", "show-dependencies", "--format", "json")
        (work / f"{label}.json").write_bytes(data)
        return json.loads(data)

    def binary(directory):
        return Path(spm(directory, "build", "--show-bin-path").decode().strip())

    def build(directory):
        spm(directory, "build", "--disable-experimental-prebuilts", "-j", "4")

    (work / "swift.txt").write_bytes(run(swift, "--version"))
    before = (app / "Package.resolved").read_bytes()
    pin, = read(app / "Package.resolved")["pins"]
    checkout = check_graph(resolve(app, "runtime"), pin, False)
    require(checkout.resolve().is_relative_to(work / "app-build"), "Expected a local SwiftPM checkout")
    build(app)
    initial = run(*SANDBOX, binary(app) / "Visit")
    require(initial == b"lane=priority linked=3\n" and before == (app / "Package.resolved").read_bytes(),
            "Unexpected initial observation or lock change")

    kit = add_tools(app)
    locks = {p: (p / "Package.resolved").read_bytes() for p in (kit, app)}
    chosen = read(app / "Package.resolved")["pins"]
    require(pin in chosen and read(kit / "Package.resolved")["pins"] == chosen, "Mismatched tool pins")
    resolve(kit, "developer")
    require(check_graph(resolve(app, "combined"), pin, True) == checkout, "A second runtime was resolved")
    env["GIT_ALLOW_PROTOCOL"] = ""
    build(kit)
    build(app)
    after = run(*SANDBOX, binary(app) / "Visit")
    require(after == initial, "Adding the binding changed the observed operation")

    prompt = check_prompt_reader(binary(app) / "PromptReader", work, env)
    tools = binary(kit)

    def verify_catalog():
        run(*SANDBOX, tools / "spec-catalog", "verify-local", "passport.json", "plan.json",
            "mapping.json", "Catalog.json")

    verify_catalog()
    for label, selected, flags in (("all", "passed", []), ("filtered", "no_result", ["--filter", "anotherTest"])):
        folder = work / label
        folder.mkdir()
        package, snapshot, xml = (folder / name for name in ("package.json", "snapshot.json", "tests.xml"))
        package.write_bytes(spm(app, "package", "describe", "--type", "json"))
        snapshot.write_bytes(run(*SANDBOX, tools / "spec-index", "--client-snapshot", app, package, "Catalog.json"))
        spm(app, "test", "--disable-experimental-prebuilts", "--disable-xctest", "-j", "4",
            "--xunit-output", xml, *flags)
        verify_catalog()
        require(package.read_bytes() == spm(app, "package", "describe", "--type", "json"), "Changed targets")
        report = run(*SANDBOX, tools / "spec-index", "--client-report", app, package, "Catalog.json", snapshot, xml)
        result = json.loads(report)
        require(result["admission"] == "not_evaluated" and result["criterion"] == "queue-choice" and
                result["testModule"] == "LaneChecks" and result["identity"]["binding"] == "lane-binding" and
                [(r["obligation"], r["status"], r.get("test")) for r in result["findings"]] ==
                [("LaneSpec.validPass", selected, "LaneChecks.directsValidPass()"),
                 ("LaneSpec.expiredPass", "missing_binding", None)],
                f"Unexpected {label} test findings")
        (folder / "report.json").write_bytes(report)
    require(all((p / "Package.resolved").read_bytes() == data for p, data in locks.items()), "Lock changed")
    return {"runtime": pin["state"]["revision"], "before": initial.decode().strip(), "after": after.decode().strip(),
            "prompt_reader": prompt, "application_network_denied": bool(SANDBOX), "git_disabled_after_resolution": True,
            "admission": "not_evaluated"}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--swift", default="swift")
    args = parser.parse_args()
    directory = args.destination.resolve()
    require(not directory.is_relative_to(ROOT), "Choose a new directory outside the SDK")
    directory.mkdir(mode=0o700)
    report = json.dumps(trial(directory, args.swift), indent=2) + "\n"
    (directory / "report.json").write_text(report)
    print(report, end="")
