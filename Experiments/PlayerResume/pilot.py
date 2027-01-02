"""Collect once. Replay only the retained, scoped projections; never invoke Swift on replay."""
import argparse
import hashlib
import json
import math
import re
import sys
from pathlib import Path
from uuid import UUID

from passport import ENTRY_SHA256, ENTRY_SOURCE, LEGACY_ENTRY_SHA256, LEGACY_PASSPORT_SHA256, PASSPORT_SHA256

HERE = Path(__file__).resolve().parent
CANDIDATE = "SPECLINK-SPEC-0052"
NODE = f"Experiments/PlayerResume/Fixtures/adopted-0052/{CANDIDATE}.yaml"
# Sealed format-2 plans may name the original address. Only the reviewed bytes are eligible.
ARCHIVED_NODE = f".specgraph-workspace/specs/nodes/{CANDIDATE}.yaml"
REVISION = "2368547b39286ebc76192e7eb1b3f82c74358ac145f50e72316cf6b8918033bb"
DRAFT = f".specgraph-workspace/docs/drafts/0012/{CANDIDATE}.yaml"
DRAFT_REVISION = "c392903558d408269866bc6bd5f5114904af391a56603b0842733d5d9c715664"
POSITION = "player.resume.preserves-position"
SILENT = "player.resume.handles-expired-token"
TESTS = ["testPolicy", "testDelivery"]
FLAGS = {"A": [], "B": ["-Xswiftc", "-DREGRESS_START"]}
ERRORS = ["unknownClipOrTime", "noDisplay", "windowNotVisible", "noDrawable", "gpuFailure",
          "unreadableMarker", "presentationCallbackTimeout", "allDrawablesDropped", "invalidPresentationTime"]
POLICY = {
    "revision": 1, "rule": "known same-session same-media player time including zero, else API",
    "effect": "first presented frame of this media and operation", "inclusiveMS": 500,
    "requiredPlayArgument": None,
    "journal": ["run", "activation", "attempt", "build", "enabled", "media", "apiMS",
                "prior", "mode", "operation", "source", "samples", "calls", "frame", "handoff",
                "entryMS", "session", "later", "firstError", "laterError", "freshProcess"],
    "observerErrors": ERRORS,
    "sample": ["operation", "call", "event", "after", "point", "code"],
    "frame": ["media", "positionMS", "marker", "presentedTime", "operation", "slot", "droppedBeforePresentation"]
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def encoded(data):
    return (json.dumps(data, allow_nan=False, sort_keys=True, indent=2) + "\n").encode()


def write(path, data):
    with path.open("xb") as handle:
        handle.write(encoded(data))


def unique_object(pairs):
    obj = dict(pairs)
    require(len(obj) == len(pairs), "duplicate JSON field")
    return obj


def read(path):
    return json.loads(path.read_bytes(), object_pairs_hook=unique_object)


def matrix():
    def case(name, mode="normal", prior=None, media="clip-a", api=42000):
        return dict(name=name, media=media, prior=prior, apiMS=api, mode=mode)

    def state(ms):
        return dict(media="clip-a", positionMS=ms)

    return [
        ("initial", "A", True, [
            case("reference"), case("recovery", "recover", state(42000)),
            case("recovery-17", "recover", state(42000), api=17000),
            case("cold", "recover", state(None)), case("known-ten", prior=state(10000)),
            case("wrong-source", "ignoreSession", state(10000)), case("wrong-video", "wrongVideo"),
            case("known-zero", prior=state(0)), case("unknown-time", prior=state(None)),
            case("other-video", media="clip-b", prior=state(10000)),
            case("new-session"), case("other-api", api=17000),
            case("plus-limit", "boundary"), case("plus-outside", "beyond"),
            case("minus-limit", "minusBoundary"), case("minus-outside", "minusBeyond")
        ]),
        ("disabled", "B", False, [case("flag-off")]),
        ("enabled", "B", True, [case("regression"), case("no-witness", "missing")]),
        ("rollback", "A", True, [case("restored")])
    ]


def expected(case):
    prior = case["prior"]
    if prior and prior["media"] == case["media"] and prior["positionMS"] is not None:
        return {"source": "player", "ms": prior["positionMS"]}
    return {"source": "api", "ms": case["apiMS"]}


def request(plan, activation, case):
    return dict(run=plan["run"], activation=activation["id"], enabled=activation["enabled"],
                attempt=case["attempt"], media=case["media"], apiMS=case["apiMS"],
                prior=case["prior"], mode=case["mode"])


def check_id(value, seen):
    require(type(value) is str and str(UUID(value)) == value.lower() and value.lower() not in seen, "invalid or reused ID")
    seen.add(value.lower())


def check_plan(root, reader=read):
    plan = reader(root / "plan.json")
    spec = reader(root / "passport.json")["spec"]
    inventory = [item["id"] for item in spec["intent"]["acceptance_criteria"]]
    require(inventory == [POSITION, SILENT], "passport inventory")
    if "format" in plan:
        require(type(plan["format"]) is int and plan["format"] == 2 and plan["node"] in (NODE, ARCHIVED_NODE),
                "expected canonical PlayerResume format 2")
        path, revision = plan["node"], REVISION
    else:
        require("node" not in plan and not (root / "outcomes.json").exists()
                and not (root / "ResumeOutcome").exists(), "draft mixed with canonical evidence")
        path, revision = DRAFT, DRAFT_REVISION
    require(plan["candidate"] == digest(root / "candidate.yaml") == revision, "candidate revision")
    require(plan["sources"].keys() & {DRAFT, NODE, ARCHIVED_NODE} == {path} and plan["sources"][path] == revision,
            "candidate source mismatch")
    pin = digest(root / "passport.json")
    require(plan["passport"] == plan["sources"].get("Experiments/PlayerResume/passport.json") == pin,
            "passport revision")
    pairs = {(LEGACY_PASSPORT_SHA256, LEGACY_ENTRY_SHA256)}
    if "format" in plan:
        pairs.add((PASSPORT_SHA256, ENTRY_SHA256))
    require((pin, plan["sources"].get(ENTRY_SOURCE)) in pairs, "passport and Entry.swift revision mismatch")
    require(plan["policy"] == POLICY and plan["tests"] == TESTS and plan["flags"] == FLAGS,
            "policy or test selection")
    require(plan["inventory"] == {POSITION: "/acceptance/0", SILENT: "/acceptance/3"},
            "criterion addresses")
    require(type(plan["dirty"]) is bool, "unknown source state")
    seen = set()
    check_id(plan["run"], seen)
    for activation, (name, build, enabled, cases) in zip(plan["history"], matrix(), strict=True):
        check_id(activation["id"], seen)
        require(type(activation["enabled"]) is bool and (activation["name"], activation["build"], activation["enabled"]) ==
                (name, build, enabled), "unexpected activation")
        for row, case in zip(activation["cases"], cases, strict=True):
            check_id(row["attempt"], seen)
            require(row == dict(case, attempt=row["attempt"], expected=expected(case)), "case changed")
    return plan, inventory, seen


def check_frame(frame, slot, operation):
    require(sorted(frame) == sorted(POLICY["frame"]), "frame fields")
    require(frame["slot"] == slot and frame["operation"] == operation, "frame scope")
    media = frame["media"]
    drops = frame["droppedBeforePresentation"]
    require(type(drops) is int and 0 <= drops < 5, "invalid skip count")
    marker = frame["marker"]
    require(type(marker) is str and len(marker) == 16 and set(marker) <= {"0", "1"}, "invalid marker")
    tag, tick = int(marker[:6], 2), int(marker[6:], 2)
    require(tag == {"clip-a": 42, "clip-b": 21}[media] and tick <= 600, "foreign marker")
    require(type(frame["positionMS"]) is int and frame["positionMS"] == tick * 100, "decoded time")
    time = frame["presentedTime"]
    require(type(time) in (int, float) and math.isfinite(time) and time > 0, "not presented")
    return tick * 100


def flow(journal, seen):
    samples = journal["samples"]
    require(len(samples) == 3 and journal["handoff"] == "linked", "incomplete execution")
    call = samples[0]["call"]
    check_id(call, seen)
    after = None
    for sample, point in zip(samples, ("decision", "input", "output"), strict=True):
        require(sample.keys() <= set(POLICY["sample"]), "sample fields")
        check_id(sample["event"], seen)
        require(sample["call"] == call and sample["operation"] == journal["operation"]
                and sample["point"] == point and sample.get("after") == after, "broken flow link")
        require(type(sample["code"]) is int, "non-integer code")
        after = sample["event"]
    require(samples[2]["code"] in (0, 1), "invalid play output")
    return [sample["code"] for sample in samples]


def matches(target, observed):
    return abs(observed - target) <= POLICY["inclusiveMS"]


def evaluate(plan, activation, case, journal, seen):
    scope = request(plan, activation, case)
    prior = scope.pop("prior")
    scope["build"] = activation["build"]
    require(journal.keys() <= set(POLICY["journal"]), "journal fields")
    for key, value in scope.items():
        require(type(journal[key]) == type(value) and journal[key] == value, "scope mismatch: " + key)
    require(type(journal["calls"]) is int and journal["freshProcess"] is True, "launch or call count")
    check_id(journal["session"], seen)
    operation = journal["operation"]
    check_id(operation, seen)
    result = dict(name=case["name"], attempt=case["attempt"], operation=operation,
                  session=journal["session"], freshProcess=True,
                  media=case["media"], expected=case["expected"], prior=prior, apiMS=case["apiMS"],
                  entry=False, executed=False, effect=None, outcome="unknown",
                  last="configured", gap=None)
    if not scope["enabled"]:
        require(journal["source"] == "disabled" and journal["calls"] == 0 and
                journal["samples"] == [] and not {"frame", "later", "firstError", "laterError", "handoff", "prior", "entryMS"}.intersection(journal),
                "disablement unconfirmed")
        return dict(result, outcome="unavailable", gap="disabled")
    if prior is None:
        require("prior" not in journal, "unexpected prior")
    elif prior["positionMS"] is None:
        require(journal["prior"] == {"media": prior["media"], "slot": "prior"}, "unknown time required")
    else:
        previous = journal["prior"]
        check_id(previous["operation"], seen)
        require(previous["media"] == prior["media"] and
                check_frame(previous, "prior", previous["operation"]) == prior["positionMS"],
                "prior not established")
    require(journal["calls"] == 1 and journal["source"] in ("api", "player"), "resume entry")
    decision, argument, accepted = flow(journal, seen)
    require(type(journal["entryMS"]) is int and journal["entryMS"] == argument, "entry mismatch")
    actual = dict(source=journal["source"], ms=decision)
    result.update(entry=True, executed=True, last="play", source=journal["source"],
                  decisionMS=decision, playMS=argument, transferEqual=argument == decision,
                  decisionCorrect=actual == case["expected"], returned=bool(accepted))
    if not result["decisionCorrect"]:
        result["gap"] = "wrong_decision"
    errors = [name for name in ["firstError", "laterError"] if name in journal]
    require(accepted + len(errors) == 1, "inconsistent play output")
    if errors:
        require(journal[errors[0]] in ERRORS, "unknown presentation error")
        result["observerError"] = journal[errors[0]]
    if "firstError" in journal:
        require("frame" not in journal and "later" not in journal, "first error with presentation")
        return dict(result, gap=result["gap"] or "presentation_error")
    require("later" not in journal or "laterError" not in journal, "later error with presentation")
    time = journal.get("prior", {}).get("presentedTime", 0)
    for key, slot in (("frame", "first"), ("later", "later")):
        if key in journal:
            frame = journal[key]
            check_frame(frame, slot, operation)
            require(frame["presentedTime"] > time, "frame order")
            time = frame["presentedTime"]
    if "later" in journal:
        result["laterMS"] = journal["later"]["positionMS"]
    if "frame" not in journal:
        return dict(result, gap=result["gap"] or "first_frame_unobserved")
    frame = journal["frame"]
    result.update(effect=frame["positionMS"], effectMedia=frame["media"], last="first_frame")
    if frame["media"] != case["media"]:
        return dict(result, outcome="violated", gap=result["gap"] or "wrong_video")
    if not matches(case["expected"]["ms"], frame["positionMS"]):
        return dict(result, outcome="violated", gap=result["gap"] or "position_outside_tolerance")
    return dict(result, outcome="met")


def inventory_files(root):
    files = {}
    for path in sorted(root.rglob("*")):
        require(not path.is_symlink(), "symlink in run")
        if path.is_file() and path != root / "seal.json":
            files[str(path.relative_to(root))] = digest(path)
    return files


def selector(root, activation, index, artifact):
    return dict(plan=digest(root / "plan.json"), channel="local", sequence=index,
                build=activation["build"], id=activation["id"], enabled=activation["enabled"],
                artifact=artifact)


def checker_digest(payload, shipped):
    require(payload, "ResumeOutcome: empty checker")
    identity = hashlib.sha256(payload).hexdigest()
    require(identity not in shipped, "ResumeOutcome: checker equals shipped artifact")
    return identity


def agreement(root, attempts, responses):
    """Check the ordered batch and retain the installation scope of each comparison."""
    require(type(responses) is list and len(responses) == len(attempts), "ResumeOutcome: incomplete batch")
    artifacts = {label: digest(root / label / "PlayerResume") for label in FLAGS}
    checker = checker_digest((root / "ResumeOutcome").read_bytes(), artifacts.values())
    scoped = []
    for (activation, case, result, journal), reply in zip(attempts, responses, strict=True):
        require(type(reply) is dict and set(reply) == {"attempt", "operation", "outcome"},
                "ResumeOutcome: unexpected response fields")
        require(reply["attempt"] == case["attempt"], f"ResumeOutcome: foreign or reordered attempt {case['name']}")
        require(reply["operation"] == result["operation"], f"ResumeOutcome: foreign operation {case['name']}")
        require(reply["outcome"] == result["outcome"], f"ResumeOutcome: verdict mismatch {case['name']}")
        path = root / activation["name"] / (case["name"] + ".json")
        projection = encoded(journal)
        require(path.read_bytes() == projection, f"ResumeOutcome: changed journal {case['name']}")
        scoped.append(dict(reply, activation=activation["id"],
                           artifact=artifacts[activation["build"]], journal=hashlib.sha256(projection).hexdigest()))
    return dict(plan=digest(root / "plan.json"), checker=checker, attempts=scoped)


def replay(root, reader=read):
    require(reader(root / "seal.json") == inventory_files(root), "changed or incomplete archive")
    plan, inventory, seen = check_plan(root, reader)
    passport = reader(root / "passport.json")
    implementation = passport["spec"]["implementation"]
    binding, = implementation["bindings"]
    require(binding["acceptance_criteria_ids"] == [POSITION], "wrong test binding")
    anchors = [entry["anchors"][0] for entry in implementation["elements"]
               if entry["id"] in binding["test_element_ids"]]
    require({anchor["symbol"] for anchor in anchors} ==
            {f"PlayerResumeTests.{test}()" for test in TESTS}, "test symbol mismatch")
    report = dict(run=plan["run"], commit=plan["commit"], dirty=plan["dirty"], authority="provider_reported",
                  admission="not_evaluated", candidate=plan.get("node", DRAFT), revision=plan["candidate"],
                  feature=passport["metadata"]["feature_id"], passport=plan["passport"],
                  policy=plan["policy"], builds={}, history=[])
    for label in FLAGS:
        info = reader(root / label / "build.json")
        require(info["plan"] == digest(root / "plan.json") and info["flags"] == FLAGS[label]
                and info["build"] == label and info["artifact"] == info["installed"] ==
                digest(root / label / "PlayerResume"), "shipping mismatch: " + label)
        require(sorted(info["passed"]) == sorted(TESTS) and
                re.fullmatch("[0-9a-f]{64}", info["testBundle"]), "test gap")
        report["builds"][label] = info
    require(report["builds"]["A"]["artifact"] != report["builds"]["B"]["artifact"], "same binary")
    attempts = []
    for index, activation in enumerate(plan["history"]):
        directory = root / activation["name"]
        build = report["builds"][activation["build"]]
        active = reader(directory / "activation.json")
        require(active == selector(root, activation, index, build["artifact"]), "activation mismatch")
        obligations = {}
        for criterion in inventory:
            obligations[criterion] = dict(pointer=plan["inventory"][criterion], attempts=[],
                                          tests=[], outcome="unobserved", gap="no_observations")
        bound = obligations[POSITION]
        bound.update(tests=build["passed"], gap=None, outcome="see_attempts")
        report["history"].append(dict(active, name=activation["name"], obligations=obligations))
        for case in activation["cases"]:
            try:
                journal = reader(directory / (case["name"] + ".json"))
                row = evaluate(plan, activation, case, journal, seen)
            except (ValueError, KeyError) as error:
                raise ValueError(f"{case['name']}: {error}") from error
            bound["attempts"].append(row)
            attempts.append((activation, case, row, journal))
    require(reader(root / "active.json") == active, "current channel differs from last activation")
    if "format" in plan:
        require((root / "outcomes.json").is_file() and (root / "ResumeOutcome").is_file(),
                "ResumeOutcome: missing comparison or checker")
        recorded = reader(root / "outcomes.json")
        require(type(recorded) is dict and type(recorded.get("attempts")) is list, "ResumeOutcome: invalid record")
        responses = [dict(attempt=item["attempt"], operation=item["operation"], outcome=item["outcome"])
                     for item in recorded["attempts"]]
        require(recorded == agreement(root, attempts, responses), "ResumeOutcome: evidence scope mismatch")
        report["format"] = plan["format"]
        report["comparison"] = dict(checker=recorded["checker"], attempts=len(responses),
                                    matched=True, evidence=digest(root / "outcomes.json"))
    report["current"] = active
    return report


def render(report):
    print(report["feature"], report["candidate"], report["revision"])
    print("HEAD", report["commit"], "dirty" if report["dirty"] else "clean", "run", report["run"])
    print("provider_reported | admission not_evaluated | play argument unrestricted | ±500ms inclusive")
    if "comparison" in report:
        comparison = report["comparison"]
        print(f"ResumeOutcome matched {comparison['attempts']} attempts | {comparison['checker']}")
    for label, build in report["builds"].items():
        print(label, "installed", build["installed"], "passed", ", ".join(build["passed"]))
    for activation in report["history"]:
        print(f"\n{activation['name']} | {activation['build']} | enabled={activation['enabled']} | "
              f"{activation['id']}")
        for name, item in activation["obligations"].items():
            print(name, item["pointer"])
            if not item["attempts"]:
                print("  no observations | tests unobserved | outcome unknown")
            else:
                print("  expected | decision | play | first | later (ms) | outcome | last | gap")
            for row in item["attempts"]:
                decision = f"{row['source']} {row['decisionMS']}" if row["executed"] else "?"
                effect = f"{row['effectMedia']} {row['effect']}" if row["effect"] is not None else "?"
                print(f"  {row['name']:<14} {row['media']} {row['expected']['source']} "
                      f"{row['expected']['ms']} | {decision} | {row.get('playMS', '?')} | "
                      f"{effect} | {row.get('laterMS', '-')} | {row['outcome']} | "
                      f"{row['last']} | {row['gap'] or '-'} {row.get('observerError', '')}".rstrip())
    print("\nCurrent", report["current"]["build"], report["current"]["id"])


def main():
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    run = commands.add_parser("run")
    run.add_argument("--scratch-path", type=Path, required=True)
    run.add_argument("--cache-path", type=Path, required=True)
    for command in (run, commands.add_parser("controls"), commands.add_parser("replay")):
        command.add_argument("directory", type=Path)
        command.add_argument("--json", action="store_true")
    args = parser.parse_args()
    if args.command == "run":
        from collect import collect
        collect(args)
    report = replay(args.directory)
    if args.command == "controls":
        from controls import check
        report = check(args.directory, report)
    if args.json or args.command == "controls":
        print(json.dumps(report, indent=2, sort_keys=True))
    else:
        render(report)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, RuntimeError, TypeError) as error:
        sys.exit(f"PlayerResume: {error}")
