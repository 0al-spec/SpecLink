"""Validate each local run before comparing semantics across independent clients."""

import hashlib
import json
import uuid
from xml.etree import ElementTree

from Examples.BoundDispatch.trial import (
    check_test_reports,
    digest,
    read,
    request,
    require,
    write,
)

# Retained positions, including the dropped consumer and the one-step refusal.
CASES = {"off": (), "direct": (), "refused": (1,), "gap": (1, 3),
         **dict.fromkeys(("correct", "masked", "standard", "choice", "output"), (1, 2, 3))}
SELECTIONS = {"bound": "printsExpress()", "filtered": "standardOrder()"}


def projection(app):
    ops = app / "operations"
    for name in ("mapping.json", "plan.json", "passport.json", "Catalog.json", "source-lock.json"):
        require(digest(ops / "inputs" / name) == digest(app / name), f"Detached input: {name}")
    lock = read(app / "source-lock.json")
    files = lock["files"]
    expected = {"Package.swift", "Package.resolved", "binding.json"}
    expected.update(str(path.relative_to(app)) for target in ("Sources", "Tests")
                    for path in (app / target).rglob("*.swift") if not path.name.endswith(".generated.swift"))
    require(set(files) == expected, "Incomplete source inventory")
    for path, pin in files.items():
        require(digest(app / path) == pin, f"Changed client source: {path}")
    revision = hashlib.sha256(json.dumps(files, sort_keys=True).encode()).hexdigest()[:40]
    mapping = read(app / "mapping.json")["client"]
    catalog = read(app / "Catalog.json")
    require(lock["revision"] == mapping["revision"] == revision
            and mapping["bind"] == read(app / "binding.json")
            and digest(app / "passport.json") == read(app / "plan.json")["passport_digest"] == catalog["passport"]["digest"]
            and catalog["client"]["planDigest"] == mapping["planDigest"] == digest(app / "plan.json")
            and catalog["client"]["mappingDigest"] == digest(app / "mapping.json")
            and digest(ops / "Catalog.json") == digest(app / "Catalog.json"), f"Stale client projection: {app}")
    return catalog, mapping


def selections(app):
    ops = app / "operations"
    check_test_reports(ops)
    before = read(ops / "bound/snapshot.json")
    require(before == read(ops / "filtered/snapshot.json")
            and before["catalogDigest"] == digest(app / "Catalog.json")
            and before["packageDigest"] == digest(app / "package.json"), "Stale test snapshot")
    require(before["sources"], "Missing source list")
    for path, pin in before["sources"].items():
        require(digest(app / path) == pin, f"Changed test input: {path}")
    result = {}
    for case, name in SELECTIONS.items():
        suite = ElementTree.parse(ops / case / "tests.xml")
        tests = suite.findall(".//testcase")
        require(len(tests) == 1 and tests[0].get("classname") == "ParcelChecks" and tests[0].get("name") == name
                and all(not suite.findall(".//" + tag) for tag in ("skipped", "failure", "error")),
                f"Wrong test selection: {case}")
        report = read(ops / case / "report.json")
        result[case] = {k: report[k] for k in ("admission", "mode", "criterion", "findings")}
    return result


def inventory(variant, app):
    # Hold immutable bytes across subsequent SwiftPM builds and fault injections.
    paths = [variant / "ParcelKit", app / "package.json", app / "Catalog.json", app / "mapping.json",
             app / "plan.json", app / "passport.json", app / "source-lock.json"]
    paths += [path for path in (app / "operations").rglob("*") if path.is_file()]
    paths += [path for path in variant.glob("*.swiftmodule/**/*") if path.is_file()]
    paths += [path for path in variant.glob("*.swiftmodule") if path.is_file()]
    for module in ("ParcelKit", "SpecLink", "SpecLinkRuntime"):
        require(any(p.suffix == ".swiftmodule" and module + ".swiftmodule" in p.parts for p in paths),
                f"Missing module {module}")
    return {str(path.relative_to(variant)): digest(path) for path in paths}


class Matrix:
    """One identity space per process, shared across the freshly run variants."""

    def __init__(self, root, expected):
        self.expected = expected
        self.root = root
        self.variants = {}
        self.reference = None
        self.ids = set()

    def claim(self, identifier):
        token = uuid.UUID(identifier)
        require(token not in self.ids, f"Reused identity {identifier}")
        self.ids.add(token)

    def record(self, name, app):
        print("Validating", name, flush=True)
        folder = self.root / name
        require(name in self.expected and name not in self.variants and app.resolve().is_relative_to(folder),
                f"Unexpected, repeated or detached variant {name}")
        ops = app / "operations"
        require({p.name for p in ops.iterdir()} == {*CASES, *SELECTIONS, "inputs", "Catalog.json"},
                f"Unexpected operation set at {app}")
        catalog, mapping = projection(app)
        artifact = digest(self.root / name / "ParcelKit")
        result = selections(app)
        for case in CASES:
            result[case] = self.operation(ops / case, catalog, mapping, artifact)
        if self.reference is None:
            self.reference = result
        changed = [key for key in self.reference if self.reference[key] != result.get(key)]
        require(not changed, f"Different cases in {name}: {changed}")
        self.variants[name] = dict(path=str(app.relative_to(self.root)), artifact=artifact,
                                   files=inventory(folder, app),
                                   catalog=digest(app / "Catalog.json"), revision=mapping["revision"],
                                   source=digest(ops / "bound/snapshot.json"))

    def operation(self, case, catalog, mapping, artifact):
        question = read(case / "request.json")
        operation = question["operationID"]
        self.claim(operation)
        expected = request(operation, artifact, case.parent / "inputs")
        if case.name == "refused":
            expected["expected"] = dict(decision="express", failure="unavailable", unchanged="STANDARD")
        elif case.name == "standard":
            expected["expected"] = dict.fromkeys(expected["expected"], "standard")
        require(question == expected, f"Foreign request: {case}")
        order = read(case / "order.json")
        require(order == dict(priority=case.name != "standard", pieces=2 if case.name == "choice" else 1),
                f"Wrong order: {case}")
        events, receipts = self.trace(case, question, catalog, mapping)
        item = dict(order=order, expected=question["expected"], effects=read(case / "effects.json"), events=events)
        if case.name == "refused":
            refusal = read(case / "refusal.json")
            require(refusal.pop("decisionDigest") == receipts[0]["digest"]
                    and not (case / "use.json").exists(), "Stale refusal")
            return dict(item, refusal=refusal)
        report = read(case / "use.json")
        context = report["context"]
        require(report["mode"] == "provider_reported" and report["admission"] == "not_evaluated"
                and context["requestDigest"] == digest(case / "request.json")
                and context["planDigest"] == question["usePlanDigest"] and context["passport"] == catalog["passport"]
                and all(context[key] == question[key] for key in
                        ("operationID", "artifactDigest", "revision", "delivery", "binding", "criterion"))
                and report["events"] == receipts, f"Detached review: {case}")
        item["review"] = {key: report[key] for key in ("status", "findings", "matches", "admission", "mode")}
        if len(events) == 3:
            item["handoff"] = read(case / "handoff.json")
        if case.name in ("correct", "masked", "gap"):
            label = read(case / "label.json")
            require(label.pop("catalogDigest") == digest(case.parent / "Catalog.json"), "Wrong catalog")
            item["label"] = label
        return item

    def trace(self, case, question, catalog, mapping):
        positions = CASES[case.name]
        paths = sorted((case / "events").iterdir())
        require([p.name for p in paths] == [f"event-{i}.json" for i in positions], f"Unexpected events: {case}")
        references, events, receipts = {}, [], []
        for position, path in zip(positions, paths):
            event = read(path)
            role = catalog["client"][("decision", "consumer", "output")[position - 1]]
            attrs = event["observation"]["attributes"]
            event_id = event["integrity"]["event_id"]
            self.claim(event_id)
            invocation = event["runtime"]["invocation_id"]
            prefix, suffix = invocation.rsplit("-", 1)
            if position == 1:
                call = prefix
                self.claim(call)
            identity = catalog["passport"]
            require(attrs["trace_sequence"] == suffix == str(position) and prefix == call
                    and event["integrity"]["idempotency_key"] == event_id
                    and event["runtime"]["operation_id"] == question["operationID"]
                    and event["delivery"]["artifact_digest"] == question["artifactDigest"]
                    and event["delivery"]["git_sha"] == question["revision"]
                    and event["implementation_element_id"] == role["element"]
                    and event["feature_passport"] == dict(passport_id=identity["id"], feature_id=identity["feature"],
                                                           version=identity["version"], digest=identity["digest"],
                                                           probe_id=role["probe"]), f"Wrong event identity: {path}")
            if position > 1:
                parent = attrs[mapping["inputLink" if position == 2 else "outputLink"]]
                if position - 1 in references:
                    require(parent == references[position - 1], f"Wrong parent: {path}")
                else:
                    # Only the known gap can point at a missing, globally unclaimed event.
                    require(case.name == "gap" and position == 3, f"Missing parent: {path}")
                    self.claim(parent)
            references[position] = event_id
            events.append([position, role["element"], role["probe"], role["field"], attrs[role["field"]]])
            receipts.append(dict(sequence=position, element=role["element"], probe=role["probe"],
                                 eventID=event_id, invocationID=invocation, digest=digest(path)))
        return events, receipts

    def finish(self):
        require(set(self.variants) == self.expected, f"Wrong variant set: {set(self.variants) ^ self.expected}")
        require(len({v["revision"] for v in self.variants.values()}) == len(self.expected), "Reused fixture revision")
        for name, metadata in self.variants.items():
            app = self.root / metadata["path"]
            projection(app)
            selections(app)
            require(metadata["files"] == inventory(self.root / name, app), f"Modified evidence in {name}")
        write(self.root / "comparison.json", self.reference)
        write(self.root / "variants.json", self.variants)
        print("Verified nine operations and two test selections per variant:", ", ".join(self.variants), flush=True)
