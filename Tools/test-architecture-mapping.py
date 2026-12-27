"""Mutate isolated public inputs. Re-pin children to exercise the joins themselves."""

import argparse
import json
from pathlib import Path
import runpy
import tempfile
from unittest.mock import patch

mapper = runpy.run_path(str(Path(__file__).with_name("check-architecture-mapping.py")))
ROOT = mapper["ROOT"]
PROOF = ROOT / mapper["PACKAGE"] / "Proof"
PINS = mapper["PINS"]
digest, verify = mapper["digest"], mapper["verify"]


def test(validator, work):
    nodes, pin = PINS["M5"]
    base = PROOF / "M5"
    rows = verify(ROOT, base, nodes, pin, validator)
    if not all(row["selectors"] or row["privateTrialRequired"] for row in rows):
        raise AssertionError("empty obligation")

    # One XCTest exercises both address resolution and static report fields.
    # Its continued presence cannot resolve the second obligation on its own.
    shared = "ArchitectureBindingTests.BindingTests/testAddressAndStaticReport"
    by_claim = mapper["index"](rows, "criterion")
    address, report = by_claim["same-address"], by_claim["static-report"]
    if (address["selectors"] != [shared] or report["selectors"] != [shared]
            or address["specID"] == report["specID"] or address["binding"] == report["binding"]):
        raise AssertionError("expected two explicit bindings with a shared test")

    def reject(reason, attempt):
        try:
            attempt()
        except ValueError as error:
            if reason in str(error):
                return
            raise
        raise AssertionError(f"accepted negative control: {reason}")

    def save(directory, name, value):
        raw = (json.dumps(value) + "\n").encode()
        (directory / name).write_bytes(raw)
        return digest(raw)

    def controls(milestone="M5"):
        return [json.loads((PROOF / milestone / name).read_bytes()) for name in ("passport.json", "plan.json", "mapping.json")]

    def check(reason, passport, plan, mapping, milestone="M5"):
        target = work / milestone
        target.mkdir(exist_ok=True)
        plan["passport_digest"] = save(target, "passport.json", passport)
        mapping.update(passport_digest=plan["passport_digest"], plan_digest=save(target, "plan.json", plan))
        changed = save(target, "mapping.json", mapping)
        reject(reason, lambda: verify(ROOT, target, PINS[milestone][0], changed, validator))

    # A caller cannot silently redirect an independently pinned plan.
    passport, plan, mapping = controls()
    scratch = work / "M5"
    scratch.mkdir()
    save(scratch, "mapping.json", mapping)
    reject("stale mapping", lambda: verify(ROOT, scratch, nodes, pin, validator))
    mapping["revision"] = "0" * 40
    check("missing Git revision or file", passport, plan, mapping)

    passport, plan, mapping = controls()
    first, second = mapping["pointers"][:2]
    first["pointer"], second["pointer"] = second["pointer"], first["pointer"]
    check("claim address changed", passport, plan, mapping)
    first["pointer"] = second["pointer"]
    check("ambiguous pointer", passport, plan, mapping)

    # SPECLINK-MAP-0030. Resolution of the selector does not establish that
    # the input is unchanged. The two contracts also select distinct tests.
    stale = by_claim["stale-inputs"]
    if (stale["selectors"] != ["ArchitectureBindingTests.BindingTests/testStaleInputs"]
            or stale["specID"] == address["specID"] or stale["binding"] == address["binding"]):
        raise AssertionError("the unchanged-input obligation requires its own selector")

    passport, plan, mapping = controls()
    criteria = mapper["index"](passport["spec"]["intent"]["acceptance_criteria"], "id")
    criteria[address["criterion"]]["text"] += " " + criteria[stale["criterion"]]["text"]
    check("claim does not match pointer", passport, plan, mapping)
    pointers = mapper["index"](mapping["pointers"], "criterion")
    pointers[stale["criterion"]]["criterion"] = address["criterion"]
    check("ambiguous criterion", passport, plan, mapping)

    passport, plan, mapping = controls()
    bindings = passport["spec"]["implementation"]["bindings"]
    selection = mapper["index"](bindings, "id")[address["binding"]]
    selection["acceptance_criteria_ids"].append(stale["criterion"])
    check("compound binding", passport, plan, mapping)

    passport, plan, mapping = controls()
    mapping["pointers"] = [item for item in mapping["pointers"] if item["criterion"] != stale["criterion"]]
    check("missing or extra acceptance binding", passport, plan, mapping)

    passport, plan, mapping = controls()
    anchors = passport["spec"]["implementation"]["elements"]
    test = next(element for element in anchors if element["role"] == "test")
    test["anchors"][0]["symbol"] = "BindingTests.testSubstitute"
    check("missing or ambiguous Swift anchor", passport, plan, mapping)

    passport, plan, mapping = controls()
    private = next(item for item in plan["checks"] if item["private_trial_required"])
    private.update(private_trial_required=False, private_trial_id="")
    check("missing or duplicate checks", passport, plan, mapping)

    for key in ("operation", "report_kind"):
        passport, plan, mapping = controls()
        plan[key] = json.loads((PROOF / "M6/plan.json").read_bytes())[key]
        check("wrong milestone operation or report", passport, plan, mapping)

    # Independent control using the shared selector from the positive pair above.
    passport, plan, mapping = controls()
    claims = passport["spec"]["intent"]["acceptance_criteria"]
    claims[:] = [item for item in claims if item["id"] != report["criterion"]]
    bindings = passport["spec"]["implementation"]["bindings"]
    bindings[:] = [item for item in bindings if item["id"] != report["binding"]]
    plan["checks"] = [item for item in plan["checks"] if item["binding_id"] != report["binding"]]
    mapping["pointers"] = [item for item in mapping["pointers"] if item["criterion"] != report["criterion"]]
    remaining, = [item for item in bindings if item["id"] == address["binding"]]
    if remaining["test_element_ids"] != [shared.split("/")[-1]]:
        raise AssertionError("shared selector lost during mutation")
    check("missing or extra acceptance binding", passport, plan, mapping)

    # Keep both the trial ID and the exact obligation fixed.
    passport, plan, mapping = controls()
    private = next(item for item in plan["checks"] if item["private_trial_required"])
    private["private_trial_id"] = "another-trial"
    check("wrong private trial", passport, plan, mapping)

    passport, plan, mapping = controls()
    public = next(item for item in plan["checks"] if item["binding_id"] == "bind-same-address")
    public.update(private_trial_required=True, private_trial_id=private["private_trial_id"])
    check("wrong private trial", passport, plan, mapping)

    # The private trial follows the stable obligation after a pointer move.
    private_rows = [row for row in rows if row["privateTrialRequired"]]
    private_row, = private_rows
    if (private_row["specID"], private_row["pointer"], private_row["criterion"], private_row["privateTrialID"]) != (
            "SPECLINK-SPEC-0044", "/acceptance/3", "private-map", "m5-real-selectors-v1"):
        raise AssertionError("misplaced private M5 trial")

    passport, plan, mapping = controls()
    public_by_id = mapper["index"](passport["spec"]["implementation"]["bindings"], "id")
    public_by_id[private_row["binding"]]["test_element_ids"] = [shared.split("/")[-1]]
    check("wrong trial selector scope", passport, plan, mapping)

    # The scale claim needs both the published tests and a private replay.
    # Move its tests to another binding so total discovery stays unchanged.
    passport, plan, mapping = controls("M7")
    linked = mapper["index"](passport["spec"]["implementation"]["bindings"], "id")
    mixed = linked["bind-isolated-scale"]["test_element_ids"]
    other = linked["bind-compatible-replays"]["test_element_ids"]
    other.extend(item for item in mixed if item not in other)
    mixed.clear()
    check("wrong trial selector scope", passport, plan, mapping, "M7")

    # Both documents are individually valid. A different milestone remains out of scope.
    other_node, other_pin = PINS["M6"]
    verify(ROOT, PROOF / "M6", other_node, other_pin, validator)
    reject("wrong milestone", lambda: verify(ROOT, PROOF / "M6", nodes, other_pin, validator))

    # Parent and child each have a legitimate /acceptance/0. Re-hash the
    # descendants after changing both texts and both targets. Stable identities
    # still have to agree with the independently reviewed parent/child split.
    parent, child = nodes
    passport, plan, mapping = controls()
    top = next(item for item in mapping["pointers"] if item["node_id"] == parent and item["pointer"] == "/acceptance/0")
    sub = next(item for item in mapping["pointers"] if item["node_id"] == child and item["pointer"] == "/acceptance/0")
    top["node_id"] = child
    check("ambiguous pointer", passport, plan, mapping)
    sub["node_id"] = parent
    criteria = mapper["index"](passport["spec"]["intent"]["acceptance_criteria"], "id")
    left, right = criteria[top["criterion"]], criteria[sub["criterion"]]
    left["text"], right["text"] = right["text"], left["text"]
    for binding in passport["spec"]["implementation"]["bindings"]:
        if binding["acceptance_criteria_ids"][0] in {left["id"], right["id"]}:
            binding["contract_ref_ids"] = [child if binding["contract_ref_ids"] == [parent] else parent]
    check("claim address changed", passport, plan, mapping)

    passport, plan, mapping = controls()
    del mapping["pointers"][0]["node_id"]
    check("missing or extra pointer field", passport, plan, mapping)

    passport, plan, mapping = controls()
    specs = passport["spec"]["contract_refs"]
    first, second = specs
    first["locator"], second["locator"] = second["locator"], first["locator"]
    check("wrong contract", passport, plan, mapping)

    passport, plan, mapping = controls()
    parent_ref, child_ref = passport["spec"]["contract_refs"]
    child_ref["locator"]["spec_sha256"] = parent_ref["locator"]["spec_sha256"]
    check("specification pin mismatch", passport, plan, mapping)

    passport, plan, mapping = controls()
    checks = passport["spec"]["implementation"]["bindings"]
    checks[0]["contract_ref_ids"] = [parent]
    check("cross-wired declaration", passport, plan, mapping)

    passport, plan, mapping = controls()
    checks = passport["spec"]["implementation"]["bindings"]
    checks[0]["contract_ref_ids"] = [parent, child]
    check("cross-wired declaration", passport, plan, mapping)

    passport, plan, mapping = controls()
    mapping["schema_version"] = 1
    check("unsupported version", passport, plan, mapping)

    # Keep all document hashes consistent even for a graph with an invalid edge.
    retained = mapper["pinned"]
    for node, relation, reason in [(parent, "depends_on", "missing selector dependency"),
                                   (child, "refines", "wrong refinement parent")]:
        passport, plan, mapping = controls()
        locator, = [ref["locator"] for ref in passport["spec"]["contract_refs"] if ref["id"] == node]
        path = Path(".specgraph-workspace") / locator["node_file"]
        node_data = mapper["yaml"].safe_load(retained(ROOT, mapping["revision"], path))
        node_data[relation] = []
        raw = mapper["yaml"].safe_dump(node_data).encode()
        locator["spec_sha256"] = digest(raw)

        def missing_edge(root, rev, requested):
            return raw if requested == path else retained(root, rev, requested)

        with patch.dict(verify.__globals__, pinned=missing_edge):
            check(reason, passport, plan, mapping)

    for name in ("passport", "plan"):
        file = base / (name + ".json")
        original = Path.read_bytes

        def edited(path):
            return original(path) + (b"\n" if path == file else b"")

        with patch.object(Path, "read_bytes", edited):
            reject("stale " + name, lambda: verify(ROOT, base, nodes, pin, validator))

    targets = [ROOT / f".specgraph-workspace/specs/nodes/{node}.yaml" for node in nodes] + [
        ROOT / mapper["PACKAGE"] / "Sources/ArchitectureBinding/Binding.swift",
        ROOT / mapper["PACKAGE"] / "Tests/ArchitectureBindingTests/BindingTests.swift"]
    for file in targets:
        with patch.object(Path, "read_bytes", edited):
            reject("stale " + file.name, lambda: verify(ROOT, base, nodes, pin, validator))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--validator", required=True, type=Path)
    parser.add_argument("--scratch", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(dir=args.scratch) as work:
        test(args.validator, Path(work))
    print("Architecture mapping controls passed.")
