"""Local seeded checks. Trust the checkout and runner, never accept an imported 'green' report."""

import argparse
from collections import Counter
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import uuid
import xml.etree.ElementTree as ET

from inventory import CONFIG, HERE, ROOT, TARGET, first_difference, inventory, read, require, sha

TESTS = Path("Tests") / TARGET
FIXTURE = Path("Sources/PlayerFixture")


def save(path, value):
    path.write_text(json.dumps(value, sort_keys=True, indent=2, ensure_ascii=False) + "\n")


def digest(path):
    return sha(path.read_bytes())


def identity(key):
    return f"{TARGET}.check_{key}()"


def artifact(binary):
    # SwiftBuild on Darwin emits a bundle; SwiftPM can also use an ELF runner
    # and a separate loadable test image. Pin both when they exist.
    candidates = [binary / f"{TARGET}.xctest/Contents/MacOS/{TARGET}", binary / f"{TARGET}.xctest",
                  binary / "GeneratedPlayerPackageTests.xctest", binary / f"{TARGET}-test-runner",
                  binary / f"{TARGET}.so"]
    images = {str(path.resolve()): digest(path) for path in candidates if path.is_file()}
    require(images, "missing test image")
    return images


def check_receipt(receipt, context, key, item):
    declaration = item["binding"]["scenario"]
    step = declaration["steps"][item["example"]["step"]]
    test, location = receipt["test"].split("/", 1)
    require(test == identity(key) and re.fullmatch(r"Generated.swift:\d+:\d+", location),
            "foreign test identity")
    path = Path(receipt["image"]).resolve().as_posix()
    require(context["images"].get(path) == receipt["imageDigest"].removeprefix("sha256:"), "foreign image")
    require(receipt["id"] == key and receipt["fault"] == context["fault"] and
            receipt["run"] == context["run"] and receipt["revision"] == context["revision"] and
            receipt["scenario"] == declaration["id"] and receipt["criterion"] == item["binding"]["criterion"]["pointer"]
            and receipt["step"] == step["pointer"], "foreign run, case or declaration")


def check_oracle(receipt, item, status):
    observed = [int(receipt["position"]), receipt["argument"], receipt["verdict"]]
    expected = list(item["example"]["expect"])
    expected[1] = "comparatorOnly" if expected[1] is None else str(expected[1])
    literal = [int(receipt["expectedPosition"]), receipt["expectedArgument"], receipt["expectedVerdict"]]
    require(literal == expected and receipt["comparison"] == status and (observed == expected) == (status == "passed"),
            "runner disagrees with the independent oracle")


def collect(directory, context, plan, selected, exit_code):
    """Intersect a new SwiftPM report with test-local receipts and the exact runnable set."""
    xml = directory / "results.xml"
    raw = xml.read_bytes()
    log = (directory / "test.log").read_bytes()
    require(sha(raw) == context["xml"] and sha(log) == context["log"] and exit_code == context["exitCode"],
            "results detached from the live SwiftPM process")
    marks = re.findall(r"PLAYER_RECEIPT ([0-9a-f]+) ([A-Za-z0-9]+) sha256:([0-9a-f]{64})", log.decode(errors="replace"))
    require(len(marks) == len(selected) and set(marks) == {
        (context["run"], key, digest(directory / (key + ".json"))) for key in selected
    }, "missing or recycled receipt in test process output")
    suite, = ET.fromstring(raw).findall("testsuite")
    require(int(suite.attrib["tests"]) == len(selected) and int(suite.attrib["errors"]) == 0 and
            int(suite.attrib["skipped"]) == 0, "incomplete suite")
    results = {}
    for case in suite.findall("testcase"):
        require(case.attrib["classname"] == TARGET, "wrong test target")
        match = re.fullmatch(r"check_([A-Za-z0-9]+)\(\)", case.attrib["name"])
        require(match and match[1] in selected and match[1] not in results, "unexpected or repeated result")
        key = match[1]
        receipt = read((directory / (key + ".json")).read_bytes())
        check_receipt(receipt, context, key, plan[key])
        failures = list(case)
        if failures:
            require(len(failures) == 1 and failures[0].tag == "failure" and
                    f"reviewed oracle {key} {context['run']}" in failures[0].attrib["message"],
                    "unexpected failure instead of the reviewed assertion")
        status = "failed" if failures else "passed"
        check_oracle(receipt, plan[key], status)
        results[key] = {**receipt, "status": status, "build": context["build"], "target": TARGET}
    failed = {key for key, result in results.items() if result["status"] == "failed"}
    require(set(results) == selected and int(suite.attrib["failures"]) == len(failed) and
            exit_code == int(bool(failed)), "test process, selection or failure count disagrees")
    return results


def execute(work, client, swift, binary, name, plan, fault, generate, omit=None, skip=None, only=None):
    directory = work / name
    directory.mkdir()
    planned = {key for key, item in plan.items() if item["status"] == "planned"}
    emitted = planned - {omit}
    selected = {only} if only else emitted - {skip}
    source = client / TESTS / "Generated.swift"
    seed = client / FIXTURE / "Seed.swift"
    source.write_text(generate(sorted(emitted)))
    seed.write_text(f"let seed: Player.Fault = .{fault}\n")
    trouble = first_difference(plan, source.read_text())
    require(trouble == ((omit, plan[omit]["binding"]["criterion"]["pointer"]) if omit else None),
            f"generated source mismatch: {trouble}")
    inventory_rows = {key: dict(item, generated=key in emitted, selected=key in selected)
                      for key, item in plan.items()}
    save(directory / "inventory.json", inventory_rows)
    shutil.copyfile(source, directory / "Generated.swift")
    shutil.copyfile(seed, directory / "Seed.swift")
    test = ["test", "--disable-xctest"]
    discovered = swift(*test, "list").stdout.decode().splitlines()
    require(sorted(discovered) == sorted(map(identity, emitted)), f"wrong discovered tests: {discovered}")
    (directory / "list.txt").write_text("\n".join(discovered) + "\n")
    files = [source, seed, client / "Package.swift", client / "Package.resolved",
             client / TESTS / "Record.swift", client / FIXTURE / "Player.swift"]

    def snapshot():
        return dict(images=artifact(binary), sources={str(p.relative_to(client)): digest(p) for p in files})

    before = snapshot()
    build = sha(json.dumps(before, sort_keys=True).encode())
    run = uuid.uuid4().hex
    context = dict(**before, build=build, run=run, fault=fault, target=TARGET,
                   revision=next(iter(plan.values()))["binding"]["criterion"]["revision"])
    save(directory / "run.json", context)
    flags = ["--skip", "check_" + skip] if skip else []
    if len(selected) == 1:
        flags = ["--filter", "check_" + next(iter(selected)) + r"\("]
    xml = directory / "results.xml"
    require(not xml.exists() and not xml.is_symlink(), "reused test report path")
    result = swift(*test, "--skip-build", "--xunit-output", xml, *flags,
                   env=dict(os.environ, PLAYER_RUN=run, PLAYER_RECEIPTS=str(directory)), check=False)
    log = result.stdout + result.stderr
    (directory / "test.log").write_bytes(log)
    require(xml.is_file() and not xml.is_symlink(), "missing fresh test report")
    context.update(log=sha(log), xml=digest(xml), exitCode=result.returncode)
    require(before == snapshot(), "test image or source changed during run")
    results = collect(directory, context, plan, selected, result.returncode)
    rows = {}
    for key, item in plan.items():
        state = item["status"]
        if state == "planned":
            state = "omitted" if key not in emitted else "no_result"
        scenario = item["binding"]["scenario"]
        rows[key] = results.get(key, {
            "status": state, "scenario": scenario["id"], "revision": scenario["revision"],
            "criterion": item["binding"]["criterion"]["pointer"],
            "step": scenario["steps"][item["example"]["step"]]["pointer"],
        })
    killed = sorted(key for key, row in rows.items() if row["status"] == "failed")
    gaps = Counter(row["status"] for row in rows.values())
    report = dict(context=context, counts=dict(gaps), cases=rows, caughtBy=killed,
                  resultSHA256=digest(directory / "results.xml"), inventorySHA256=digest(directory / "inventory.json"))
    save(directory / "account.json", report)
    print(name, dict(gaps), killed, flush=True)
    return report


def revision_controls(generator, work, plan, source):
    row = plan["restart"]["binding"]["scenario"]
    pointer = row["steps"][2]["pointer"]
    diagnostic = (row["id"], pointer)
    node = HERE.parents[1] / read(CONFIG.read_bytes())["node"]["path"]
    lines = node.read_text().splitlines(keepends=True)
    start = next(i for i, line in enumerate(lines) if line.strip() == "- id: " + row["id"])
    position = next(i for i in range(start, len(lines)) if lines[i].strip().startswith("- Then "))
    require(lines[position+1].strip().startswith("- And "), "expected adjacent regression assertions")
    require(first_difference(plan, source) is None, "typed declarations differ before mutation")
    step = next(line for line in source.splitlines(keepends=True) if pointer in line)
    following = next(line for line in source.splitlines(keepends=True) if row["steps"][3]["pointer"] in line)
    for operation, replacement, projected in [
        ("drop", [], ""), ("swap", [lines[position+1], lines[position]], following + step),
        ("rewrite", [lines[position].replace("violates", "meets")], step.replace("violates", "meets") + following)
    ]:
        candidate = work / (operation + ".yaml")
        end = position + (1 if operation == "drop" else 2)
        candidate.write_text("".join(lines[:position] + replacement + lines[end:]))
        result = subprocess.run([generator, CONFIG, candidate], capture_output=True)
        require(result.returncode == 1 and not result.stdout and " ".join(diagnostic) in result.stderr.decode(),
                f"unlocated declaration drift: {operation}")
        changed = source.replace(step + following, projected if operation != "drop" else following)
        require(changed.count("@Test func") == source.count("@Test func") and
                first_difference(plan, changed) == diagnostic, "lost first differing assertion")
    systematic = "".join(line for line in source.splitlines(keepends=True)
                         if not ("SwiftStepAddress(" in line and "Then " in line))
    first = next(v["binding"]["scenario"] for v in plan.values() if v["status"] == "planned")
    require(first_difference(plan, systematic) == (first["id"], first["steps"][2]["pointer"]),
            "accepted a systematic template omission")
    return dict(scenario=row["id"], pointer=pointer, rejected=["drop", "swap", "rewrite", "systematic"])


def statement_controls(plan, source):
    numeric = "Player.compare(41499, to: 42000)"
    order = "[.video(42000), .video(0)]"
    oracle = "let expected = Player.Result(42000, .comparatorOnly, .met)"
    actual = "let actual = Player.Result(42000, .comparatorOnly, " + numeric + ")"
    mutations = [
        ("sameVerdict", numeric, "Player.compare(42501, to: 42000)"),
        ("truncated", order, "[.video(42000)]"),
        ("oracle", oracle, oracle.replace(".met", ".violated")),
        ("duplicateInput", actual, actual + "\n" + actual),
        ("droppedInput", actual, ""),
        ("duplicateExpectation", oracle, oracle + "\n" + oracle),
        ("droppedExpectation", oracle, ""),
    ]
    for label, before, after in mutations:
        require(before in source, "obsolete negative example " + label)
        try:
            first_difference(plan, source.replace(before, after, 1))
        except ValueError as error:
            require(any(reason in str(error) for reason in
                        ("comparator input", "ordered slots", "literal oracle", "missing or extra statement")),
                    "unrelated source rejection")
            continue
        raise ValueError("accepted source rewrite " + label)
    return [label for label, _, _ in mutations]


def catalog_controls(review, raw, plan, source):
    def row(catalog, case):
        scenario = plan[case]["binding"]["scenario"]["id"]
        return next(v for v in catalog["rows"] if v["scenario"]["id"] == scenario)

    def refusal(catalog, expected):
        try:
            inventory(review, catalog)
        except ValueError as error:
            require(expected in str(error), f"unrelated binding refusal: {error}")
            return
        raise ValueError("accepted an unreviewed address projection")

    # Reproduce a coordinated error in the resolver and emitted test. Checking
    # them only against one another would accept the foreign criterion.
    def criterion_line(case):
        return source.split("@Test func check_" + case + "() throws {\n", 1)[1].splitlines()[0]

    for key, donor in (("restart", "knownTen"), ("knownZero", "restart"), ("loss", "knownTen")):
        edited = read(raw)
        row(edited, key)["criterion"] = row(edited, donor)["criterion"]
        refusal(edited, "redirected scenario binding")
        block = "@Test func check_" + key + "() throws {\n"
        edited_source = source.replace(block + criterion_line(key), block + criterion_line(donor), 1)
        require(source != edited_source, "ineffective assertion mutation")
        try:
            first_difference(plan, edited_source)
        except ValueError as error:
            require("wrong criterion or revision" in str(error), "unrelated Swift refusal")
            continue
        raise ValueError("accepted foreign criterion in " + key)
    edited = read(raw)
    row(edited, "loss")["properties"].append(plan["token"]["example"]["criterion"])
    refusal(edited, "redirected scenario binding")
    edited = read(raw)
    row(edited, "loss")["criterion"]["text"] += " altered"
    refusal(edited, "different reviewed address projection")
    edited = read(raw)
    row(edited, "loss")["scenario"]["steps"].reverse()
    refusal(edited, "different reviewed address projection")
    return review["catalogSHA256"]


def replay_controls(control, mutant, plan):
    key = "lower"
    receipt = control["cases"][key]
    require(control["context"]["build"] != mutant["context"]["build"], "mutant reused control image")
    for field, value in (("run", mutant["context"]["run"]), ("revision", "foreign"),
                         ("images", {receipt["image"]: "0" * 64}), ("fault", "strict")):
        try:
            check_receipt(receipt, dict(control["context"], **{field: value}), key, plan[key])
        except ValueError:
            continue
        raise ValueError("accepted a stale control result for " + field)


def pinned(raw):
    require(sha(raw) == "4d85f69d017fd36760dc5b0d73a4f5cd98647013b85967badbb0735c70307a02",
            "unreviewed example table")
    return read(raw)


def exercise(args):
    work = args.work.resolve()
    require(not work.is_relative_to(HERE) and not args.scratch_path.resolve().is_relative_to(HERE),
            "stage generated tests outside the package")
    work.mkdir(parents=True, exist_ok=False)
    client = work / "Experiments/GeneratedPlayerTests"
    client.mkdir(parents=True)
    (work / "Developer").symlink_to(ROOT / "Developer", target_is_directory=True)
    for name in ("Package.swift", "Package.resolved", "Sources", "Tests"):
        src = HERE / name
        if src.is_dir():
            shutil.copytree(src, client / name)
        else:
            shutil.copyfile(src, client / name)
    # The fixture is not a shippable player. Only the staged package receives a mutation.
    (client / FIXTURE / "Seed.swift").write_text("let seed: Player.Fault = .control\n")

    def swift(action, *command, env=None, check=True):
        invocation = ["swift", action, "--package-path", str(client), "--scratch-path",
                      str(args.scratch_path.resolve()), "--cache-path", str(args.cache_path.resolve()),
                      "--force-resolved-versions", "-j", "4", *command]
        result = subprocess.run(invocation, capture_output=True, env=env, timeout=1200)
        if check and result.returncode:
            raise ValueError((result.stderr + result.stdout)[-3000:].decode(errors="replace"))
        return result

    swift("build", "--product", "GeneratePlayerTests")
    binary = Path(swift("build", "--show-bin-path").stdout.decode().strip()).resolve(strict=True)
    require(binary.is_relative_to(args.scratch_path.resolve()), "foreign scratch")
    generator = binary / "GeneratePlayerTests"
    catalog = subprocess.check_output([generator, CONFIG])
    (work / "addresses.json").write_bytes(catalog)
    reviewed = HERE / "review.json"
    snapshot = reviewed.read_bytes()
    review = pinned(snapshot)
    table = work / "review.json"
    table.write_bytes(snapshot)

    def generate(keys):
        require(table.read_bytes() == reviewed.read_bytes() == snapshot, "review changed during generation")
        return subprocess.check_output([generator, CONFIG, table, *keys]).decode()

    plan = inventory(review, read(catalog))
    baseline = {k: item for k, item in plan.items() if not item["example"].get("regression")}
    keys = sorted(key for key, item in plan.items() if item["status"] == "planned")
    source = generate(keys)
    require(catalog == subprocess.check_output([generator, CONFIG]) and
            source == generate(keys), "nondeterministic bindings or tests")

    drift = revision_controls(generator, work, plan, source)
    drift["statementMutations"] = statement_controls(plan, source)
    drift["reviewedCatalog"] = catalog_controls(review, catalog, plan, source)
    for revision in (snapshot.replace(b'41500', b'41501'),
                     json.dumps(dict(review, examples=review["examples"][:-1])).encode()):
        try:
            pinned(revision)
        except ValueError as error:
            require(str(error) == "unreviewed example table", "unexpected plan diagnostic")
            continue
        raise ValueError("accepted an edited plan")
    for expectation in (None, [42000, 42000, "Player.resume()"], [42000, 42000, "journal.first"]):
        bad = read((HERE / "review.json").read_bytes())
        bad["examples"][0]["expect"] = expectation
        try:
            inventory(bad, read(catalog))
        except ValueError as error:
            require(str(error) in ("missing expectation", "expected a literal oracle"), "unrelated refusal")
            continue
        raise ValueError("accepted an unavailable or implementation-derived oracle")

    def run(name, fault, failures, suite=plan, **flags):
        report = execute(work, client, swift, binary, name, suite, fault, generate, **flags)
        require(report["caughtBy"] == sorted(failures), f"unexpected mutation matrix in {name}")
        return report

    control = run("control", "control", [])
    strict = run("strict", "strict", ["lower", "upper"])
    replay_controls(control, strict, plan)
    # Same target and passing inventory. A previous XML or stream still cannot
    # be substituted for the one captured at the process boundary.
    for field in ("xml", "log"):
        foreign = dict(control["context"], **{field: "0" * 64})
        try:
            collect(work / "control", foreign, plan, set(keys), 0)
        except ValueError as error:
            require("detached" in str(error), "unexpected process diagnostic")
            continue
        raise ValueError("accepted a detached " + field)
    for field, value in (("position", "0"), ("argument", "0"), ("verdict", "unknown"),
                         ("expectedVerdict", "unknown"), ("expectedPosition", "0"), ("expectedArgument", "0")):
        receipt = control["cases"]["restart"]
        altered = dict(receipt, **{field: value})
        try:
            check_oracle(altered, plan["restart"], "passed")
        except ValueError:
            continue
        raise ValueError("accepted a fabricated " + field)
    ordering = run("anyMatch", "anyMatch", ["restart", "loss"])
    run("ignoreVideo", "ignoreVideo", ["wrongVideo"])
    run("closeLoss", "closeLoss", ["loss"])
    before = run("before", "control", [], baseline)
    survivor = run("survivor", "forgetZero", [], baseline)
    regression = run("regression", "forgetZero", ["knownZero"])
    before_sources = before["context"]["sources"]
    require(before_sources[str(TESTS / "Generated.swift")] ==
            survivor["context"]["sources"][str(TESTS / "Generated.swift")] and
            before["counts"]["passed"] == survivor["counts"]["passed"] == 10 and
            set(plan) - set(baseline) == {"knownZero"}, "not a one-case extension")
    trio = {key: plan[key] for key in ("lower", "upper", "restart")}
    omitted = run("omitted", "control", [], trio, omit="restart")
    filtered = run("filtered", "control", [], skip="restart")
    repeated = run("onlyRestart", "control", [], only="restart")
    require(omitted["counts"] == {"passed": 2, "omitted": 1} and
            filtered["cases"]["restart"]["status"] == "no_result" and
            filtered["cases"]["token"]["status"] == "missing_binding" and
            repeated["counts"]["passed"] == 1 and repeated["cases"]["restart"]["status"] == "passed" and
            repeated["cases"]["lower"]["status"] == "no_result" and
            repeated["cases"]["loss"]["status"] == "no_result", "recycled selection")
    loss = control["cases"]["loss"]
    require(loss["verdict"] == "unknown", "a successful assertion concealed a missing slot")
    retained = {}
    for key, report in (("restart", ordering), ("knownZero", regression)):
        example = plan[key]["example"]
        link = review["counterexamples"][key]
        receipt = report["cases"][key]
        require(receipt["status"] == "failed" and receipt["fault"] == link["fault"] and
                control["cases"][key]["status"] == "passed", "unconfirmed counterexample")
        retained[key] = dict(**link, revision=review["revision"], node=review["node"],
                             criterionID=review["criterion"], literal=example["expect"],
                             control=control["context"]["run"], failedRun=report["context"]["run"])
    summary = dict(trust="provider_reported", bdd_verdict="not_evaluated", admission="not_evaluated",
                   scope="local_model", revision=review["revision"], drift=drift,
                   inventory=digest(work / "control" / "inventory.json"), catalog=sha(catalog),
                   authority=digest(HERE / "review.json"), generated=digest(work / "control" / "Generated.swift"),
                   survived={"forgetZero": survivor["context"]["run"]},
                   retained=retained,
                   rejectedReplays=["run", "revision", "images", "fault", "xml", "log"])
    summary["runs"] = {p.parent.name: digest(p) for p in sorted(work.glob("*/account.json"))}
    save(work / "summary.json", summary)
    print("Escaped: forgetZero -> knownZero. Repeatable local checks complete.", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for flag in ("--work", "--scratch-path", "--cache-path"):
        parser.add_argument(flag, type=Path, required=True)
    exercise(parser.parse_args())
