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


def test(validator, scratch):
    node, pin = PINS["M5"]
    base = PROOF / "M5"
    rows = verify(ROOT, base, node, pin, validator)
    if not all(row["selectors"] or row["privateTrialRequired"] for row in rows):
        raise AssertionError("empty obligation")

    def reject(reason, attempt):
        try:
            attempt()
        except ValueError as error:
            if reason in str(error):
                return
            raise
        raise AssertionError(f"accepted negative control: {reason}")

    def save(name, value):
        raw = (json.dumps(value) + "\n").encode()
        (scratch / name).write_bytes(raw)
        return digest(raw)

    def controls():
        return [json.loads((base / name).read_bytes()) for name in ("passport.json", "plan.json", "mapping.json")]

    def check(reason, passport, plan, mapping):
        plan["passport_digest"] = save("passport.json", passport)
        mapping.update(passport_digest=plan["passport_digest"], plan_digest=save("plan.json", plan))
        changed = save("mapping.json", mapping)
        reject(reason, lambda: verify(ROOT, scratch, node, changed, validator))

    # A caller cannot silently redirect an independently pinned plan.
    passport, plan, mapping = controls()
    save("mapping.json", mapping)
    reject("stale mapping", lambda: verify(ROOT, scratch, node, pin, validator))
    mapping["revision"] = "0" * 40
    check("missing Git revision or file", passport, plan, mapping)

    passport, plan, mapping = controls()
    first, second = mapping["pointers"][:2]
    first["pointer"], second["pointer"] = second["pointer"], first["pointer"]
    check("claim does not match pointer", passport, plan, mapping)
    first["pointer"] = second["pointer"]
    check("ambiguous pointer", passport, plan, mapping)

    passport, plan, mapping = controls()
    first, second = mapping["pointers"][:2]
    criteria = passport["spec"]["intent"]["acceptance_criteria"]
    criteria[0]["text"] += " " + criteria[1]["text"]
    check("claim does not match pointer", passport, plan, mapping)
    # One compound criterion may not discharge both claims. Removing the second
    # mapping must still be visible even if both point at the same test.
    second["criterion"] = first["criterion"]
    check("ambiguous criterion", passport, plan, mapping)
    mapping["pointers"].pop(1)
    check("missing or extra acceptance binding", passport, plan, mapping)

    passport, plan, mapping = controls()
    bindings = passport["spec"]["implementation"]["bindings"]
    bindings[0]["acceptance_criteria_ids"] += bindings[1]["acceptance_criteria_ids"]
    check("compound binding", passport, plan, mapping)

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

    # Both documents are individually valid. A different milestone remains out of scope.
    other_node, other_pin = PINS["M6"]
    verify(ROOT, PROOF / "M6", other_node, other_pin, validator)
    reject("wrong milestone", lambda: verify(ROOT, PROOF / "M6", node, other_pin, validator))

    for name in ("passport", "plan"):
        file = base / (name + ".json")
        original = Path.read_bytes

        def edited(path):
            return original(path) + (b"\n" if path == file else b"")

        with patch.object(Path, "read_bytes", edited):
            reject("stale " + name, lambda: verify(ROOT, base, node, pin, validator))

    targets = [ROOT / f".specgraph-workspace/specs/nodes/{node}.yaml",
               ROOT / mapper["PACKAGE"] / "Sources/ArchitectureBinding/Binding.swift",
               ROOT / mapper["PACKAGE"] / "Tests/ArchitectureBindingTests/BindingTests.swift"]
    for file in targets:
        with patch.object(Path, "read_bytes", edited):
            reject("stale " + file.name, lambda: verify(ROOT, base, node, pin, validator))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--validator", required=True, type=Path)
    parser.add_argument("--scratch", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(dir=args.scratch) as work:
        directory = Path(work) / "M5"
        directory.mkdir()
        test(args.validator, directory)
    print("Architecture mapping controls passed.")
