"""Run generated TicketGate consumer checks independently of the linked ticket rule."""
import argparse
from pathlib import Path
import subprocess
from xml.etree import ElementTree

from check import (CONSUMES, FLOW, HERE, PRODUCES, ROOT, build_tools, change, describe,
                   digest, index, project, read, require, run, stage, test, variant, verify, write)

ACTION = "--emit-consumer-checks"
CASES = HERE / "use-cases.json"
CHECKS = Path("Tests/GateChecks/Use.generated.swift")
NAMES = [f"specLinkUse_d{d}_c{c}()" for d in range(2) for c in range(2)]
BOTH = (CONSUMES, PRODUCES)


def results(xml):
    suite = ElementTree.parse(xml)
    require(not any(suite.findall(".//" + tag) for tag in ("error", "skipped")), "Broken or skipped test")
    rows = {}
    for node in suite.findall(".//testcase"):
        name = node.get("name")
        require(node.get("classname") == "GateChecks" and name not in rows, "Unexpected module or duplicate test")
        failures = []
        for failure in node.findall("failure"):
            message = failure.get("message", "")
            label = message.split(": ")[-1]
            require(message.startswith("Expectation failed: ") and label in ("consumerResult", "output"), message)
            failures.append(label)
        rows[name] = sorted(failures)
    require(set(rows) == set(NAMES), f"Wrong Swift Testing selection: {rows}")
    return rows


def matrix(app, tools, flags):
    folder = app / "matrix"
    folder.mkdir()
    snapshot, xml = folder / "snapshot.json", folder / "tests.xml"
    describe(app, flags)
    snapshot.write_text(index(app, tools, "--client-snapshot"))
    command = ["swift", "test", *flags, "--disable-xctest", "--filter", "specLinkUse_", "--xunit-output", xml]
    result = subprocess.run(command, cwd=app, capture_output=True, text=True)
    if not xml.is_file() or result.returncode not in (0, 1):
        raise RuntimeError(f"{app}: runner exited {result.returncode}\n{result.stdout[-800:]}\n{result.stderr[-1800:]}")
    rows = results(xml)
    require(result.returncode == int(any(rows.values())), "Swift Testing exit disagrees with failures")
    describe(app, flags)
    report = folder / "report.json"
    report.write_text(index(app, tools, "--client-report", snapshot, xml))
    data = read(report)
    require(data["admission"] == "not_evaluated" and data["sourceDigest"] == digest(snapshot)
            and data["xunitDigest"] == digest(xml) and data["identity"]["catalogDigest"] == digest(app / "Catalog.json")
            and data["findings"] == [dict(criterion="ticket-expiry", obligation="GateSpec.expiry",
                                          test="GateChecks.closesAtExpiry()", status="no_result")], "Wrong filtered evidence")
    return rows, data


def trial(work, tools, flags, name, source, failures, expiry):
    app = stage(work / name, source, flags)
    project(app, tools)
    index(app, tools, "--emit-flow", "mapping.json", FLOW)
    describe(app, flags)
    index(app, tools, ACTION, CASES, CHECKS)
    generated = digest(app / CHECKS)
    cases = digest(CASES)
    require(digest(app / "Catalog.json") in (app / FLOW).read_text(), "Stale adapter")
    header = (app / CHECKS).read_text().splitlines()
    require("// Catalog: " + digest(app / "Catalog.json") in header and "// CASES: " + cases in header,
            "Wrong generated input pins")
    describe(app, flags)
    index(app, tools, ACTION, CASES, CHECKS)
    require(generated == digest(app / CHECKS), "Non-deterministic generation")
    rows, report = matrix(app, tools, flags)
    require(rows == {case: failures.get(i, []) for i, case in enumerate(NAMES)}, f"{name}: {rows}")
    bound = test(app, tools, flags, "bound", "closesAtExpiry", expiry)
    verify(app, bound, BOTH)
    expiry_report = read(app / "bound/report.json")
    require(expiry_report["sourceDigest"] == report["sourceDigest"], "Changed snapshot between selections")
    require(bound == read(app / "matrix/snapshot.json") and digest(CASES) == cases
            and bound["sources"][str(CHECKS)] == generated, "Stale test inputs")
    return dict(cases=cases, catalog=bound["catalogDigest"], adapter=bound["sources"][str(FLOW)],
                checks=generated, snapshot=report["sourceDigest"], xunit=report["xunitDigest"],
                failedExpectations=rows, filtered=report["findings"][0]["status"],
                expiry=expiry_report["findings"][0]["status"], expiryXunit=expiry_report["xunitDigest"],
                admission=report["admission"])


def refusals(work, tools, flags):
    usage = "Usage: spec-index " + ACTION
    require("spec-index " + ACTION in run(work, tools / "spec-index", ACTION, "--help"), "Missing help")
    run(work, tools / "spec-index", ACTION, "--invalid", reject=usage)
    for role in BOTH:
        app = stage(work / ("only-" + role[1:9]), variant((role,)), flags)
        project(app, tools)
        index(app, tools, ACTION, CASES, CHECKS, reject="Expected exactly one @Consumes and one @Produces")
        require(not (app / CHECKS).exists(), "Emitted without both roles")

    app = stage(work / "negative", variant(BOTH), flags)
    project(app, tools)
    index(app, tools, ACTION, CASES, CHECKS)
    describe(app, flags)
    original = digest(app / CHECKS)
    for key, before, after in (("criterion", "ticket-expiry", "other"), ("binding", "gate-binding", "other"),
                               ("context", "Проходите", "Билет недействителен"),
                               ("decision", "admit", "deny")):
        bad = app / (key + ".json")
        bad.write_text(change(CASES.read_text(), before, after))
        diagnostic = "CASES criterion or binding mismatch" if key in ("criterion", "binding") else "Expected two distinct values"
        index(app, tools, ACTION, bad, CHECKS, reject=diagnostic)
        require(digest(app / CHECKS) == original, "Changed checks after refusal")
    # Replaying an earlier report against a modified generated check must fail.
    snapshot = app / "before.json"
    snapshot.write_text(index(app, tools, "--client-snapshot"))
    (app / CHECKS).write_text((app / CHECKS).read_text() + "// Changed after snapshot\n")
    xml = work / "baseline/Experiments/TicketGate/matrix/tests.xml"
    index(app, tools, "--client-report", snapshot, xml, reject="Client source or binding changed during testing")
    manual = CHECKS.with_name("Manual.swift")
    (app / manual).write_text("// Handwritten\n")
    describe(app, flags)
    index(app, tools, ACTION, CASES, manual, reject="Refusing to replace unrecognized Swift")
    require((app / manual).read_text() == "// Handwritten\n", "Overwrote manual source")


def check_use(work, flags):
    work.mkdir(parents=True)
    tools = build_tools(work, flags)
    source = variant(BOTH)
    drive = "command.access == .admit ? .unlock : .lock"
    state = "motion == .unlock ? .open : .closed"
    inverse = change(source, drive, "command.access == .deny ? .unlock : .lock")
    wrong_state = "motion == .lock ? .open : .closed"
    both = ["consumerResult", "output"]
    trials = {}
    for name, edited, failures, expiry in (
        ("baseline", source, {}, "passed"),
        ("text", change(source, drive, 'command.text == "Проходите" ? .unlock : .lock'), {1: both, 2: both}, "passed"),
        ("constant", change(source, drive, ".lock"), {2: both, 3: both}, "passed"),
        ("inverse", inverse, dict.fromkeys(range(4), both), "failed"),
        ("output", change(source, state, wrong_state), dict.fromkeys(range(4), ["output"]), "failed"),
        ("masked", change(inverse, state, wrong_state), dict.fromkeys(range(4), ["consumerResult"]), "passed"),
        ("rule", change(source, "presentedAt < ticket.validUntil", "presentedAt <= ticket.validUntil"), {}, "failed"),
    ):
        trials[name] = trial(work, tools, flags, name, edited, failures, expiry)
        print(name, trials[name]["failedExpectations"], "expiry", expiry, flush=True)
    refusals(work, tools, flags)
    write(work / "result.json", dict(trials=trials, refusals=["unknownFlag", "missingConsumer", "missingOutput",
                                                             "criterion", "binding", "context", "decision", "staleSnapshot", "overwrite"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("work", type=Path)
    parser.add_argument("--build-system", choices=["native"])
    parser.add_argument("--scratch-path", type=Path, required=True)
    parser.add_argument("--cache-path", type=Path, required=True)
    args = parser.parse_args()
    work, scratch, cache = [p.resolve() for p in (args.work, args.scratch_path, args.cache_path)]
    require(not any(p.is_relative_to(ROOT) for p in (work, scratch, cache)), "Use external directories")
    require(not work.exists() and not scratch.exists(), "Choose new work and scratch directories")
    flags = ["--scratch-path", scratch, "--cache-path", cache, "--disable-experimental-prebuilts",
             "--force-resolved-versions", "-j", "4"]
    # Successive staged packages have the same name and distinct source paths.
    flags.append("--disable-build-manifest-caching")
    if args.build_system:
        flags.extend(["--build-system", args.build_system])
    check_use(work, flags)


if __name__ == "__main__":
    main()
