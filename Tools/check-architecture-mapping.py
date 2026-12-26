"""Resolve the complete local ArchitectureBinding plan. This command executes no trial."""

import argparse
import hashlib
import json
from functools import lru_cache
from pathlib import Path
import re
import subprocess
import sys

import yaml

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = Path("Experiments/ArchitectureBinding")
# Independent of the three documents. Recheck the full mapping before changing this pin.
PINS = {
    "M5": ("SPECLINK-SPEC-0044", "sha256:ee60a82b77245ff47d92414b840ea5c914d60ac21fb91be95fe7c61ad2be027d"),
    "M6": ("SPECLINK-SPEC-0045", "sha256:4c68a1f7fab9b8304a0641eb5b1c543b69b270e61bccf7312b4e2b2912ee6015"),
    "M7": ("SPECLINK-SPEC-0046", "sha256:bce8d1e7e11625352835d5c9eea321d0daa9235f6de859de5ef53264af34bf43"),
    "M8": ("SPECLINK-SPEC-0047", "sha256:bc75b77a77470401cdcebcc37d09d940ee73572a3f55475944909d9367822e69"),
}

OPERATIONS = {
    "M5": ("M5.bind", "static_binding"),
    "M6": ("M6.measure", "quantitative_observation"),
    "M7": ("M7.compare", "controlled_comparison"),
    "M8": ("M8.evaluate", "criterion_evaluation"),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return "sha256:" + hashlib.sha256(data).hexdigest()


def unique(pairs):
    result = {}
    for name, value in pairs:
        require(name not in result, "duplicate JSON field")
        result[name] = value
    return result


def checked_document(path, expected):
    data = path.read_bytes()
    require(digest(data) == expected, f"stale {path.name}")
    document = json.loads(data, object_pairs_hook=unique)
    require(type(document["schema_version"]) is int and document["schema_version"] == 1, "unsupported version")
    return document


@lru_cache(maxsize=None)
def at_revision(root, revision, path):
    try:
        return subprocess.check_output(["git", "show", f"{revision}:{path}"], cwd=root, stderr=subprocess.PIPE)
    except subprocess.CalledProcessError as error:
        raise ValueError("missing Git revision or file") from error


def pinned(root, revision, path):
    file = root / path
    require(file.resolve(strict=True) == file, "noncanonical input")
    retained = at_revision(root, revision, path)
    require(retained == file.read_bytes(), f"stale {path.name}")
    return retained


def declaration(root, locator, revision):
    node = locator["node_id"]
    require(re.fullmatch(r"SPECLINK-SPEC-[0-9]{4}", node), "invalid node ID")
    path = Path(f"specs/nodes/{node}.yaml")
    require(locator["workspace"] == "speclink" and locator["node_file"] == str(path), "wrong workspace or node")
    raw = pinned(root, revision, ".specgraph-workspace" / path)
    require(digest(raw) == locator["spec_sha256"], "specification pin mismatch")
    spec = yaml.safe_load(raw)
    require(spec["id"] == node and spec["status"] == locator["review_state"], "declaration mismatch")
    return spec["acceptance"]


def swift_anchor(root, element, revision):
    anchor, = element["anchors"]
    *types, method = anchor["symbol"].split(".")
    test = element["role"] == "test"
    module = "ArchitectureBindingTests" if test else "ArchitectureBinding"
    folder = "Tests" if test else "Sources"
    path = PACKAGE / folder / module / Path(anchor["path"]).name
    require(anchor["repository"] == "speclink" and anchor["revision"] == revision
            and anchor["language"] == "swift" and anchor["module"] == module
            and anchor["path"] == str(path) and path.suffix == ".swift", "invalid Swift anchor")
    source = pinned(root, revision, path).decode()
    # Limited to the indentation and declaration forms of the pinned package.
    indent = ""
    require(types and re.fullmatch(r"[A-Za-z_]\w*", method), "invalid member")
    for owner in types:
        require(re.fullmatch(r"[A-Za-z_]\w*", owner), "invalid owner")
        header = rf"^{indent}(?:private )?(?:final class|struct|enum|extension) {owner}(?=[ :{{])"
        block = re.findall(rf"(?ms){header}.*?^{indent}}}", source)
        require(len(block) == 1, "missing or ambiguous type")
        source = block[0]
        indent += "    "
    name = "init" if method == "init" else f"func {method}"
    require(len(re.findall(rf"(?m)^{indent}(?:(?:private|static) )*{name}\(", source)) == 1,
            "missing or ambiguous Swift anchor")
    if test:
        suite, = types
        require(f"final class {suite}: XCTestCase" in source and f"func {method}()" in source
                and method.startswith("test"), "invalid XCTest anchor")
        return f"{module}.{suite}/{method}"
    return anchor["symbol"]


def index(items, key):
    table = {}
    for item in items:
        identifier = item[key]
        require(identifier not in table, f"ambiguous {key}")
        table[identifier] = item
    return table


def verify(root, directory, node, expected, validator):
    mapping = checked_document(directory / "mapping.json", expected)
    revision = mapping["revision"]
    require(re.fullmatch("[0-9a-f]{40}", revision), "expected a full Git revision")
    path = directory / "passport.json"
    passport = checked_document(path, mapping["passport_digest"])
    plan = checked_document(directory / "plan.json", mapping["plan_digest"])
    require(plan["profile"] == "architecture_binding_v1" and plan["passport_digest"] == mapping["passport_digest"],
            "wrong profile or passport")
    subprocess.run([validator, "validate", path], check=True, capture_output=True)
    spec = passport["spec"]
    contract, = spec["contract_refs"]
    require(contract["provider"] == "specgraph" and contract["relation"] == "implements", "wrong contract")
    locator = contract["locator"]
    require(locator["node_id"] == node, "wrong milestone")
    acceptance = declaration(root, locator, revision)
    implementation = spec["implementation"]
    elements = index(implementation["elements"], "id")
    symbols = {key: swift_anchor(root, item, revision) for key, item in elements.items()}
    criteria = index(spec["intent"]["acceptance_criteria"], "id")
    checks = index(plan["checks"], "binding_id")
    pointers = index(mapping["pointers"], "criterion")
    destinations = index(mapping["pointers"], "pointer")
    require(set(pointers) == set(criteria) and set(destinations) == {f"/acceptance/{i}" for i in range(len(acceptance))},
            "missing or extra acceptance binding")
    require((plan["operation"], plan["report_kind"]) == OPERATIONS[directory.name.split("-")[0]],
            "wrong milestone operation or report")
    rows = []
    covered = set()
    bindings = index(implementation["bindings"], "id")
    require(set(bindings) == set(checks), "unplanned binding")
    for key, binding in bindings.items():
        require(len(binding["acceptance_criteria_ids"]) == 1, "compound binding")
        criterion, = binding["acceptance_criteria_ids"]
        require(criterion not in covered and binding["contract_ref_ids"] == [contract["id"]], "ambiguous binding")
        covered.add(criterion)
        pointer = pointers[criterion]["pointer"]
        claim = criteria[criterion]["text"]
        require(claim == acceptance[int(pointer.split("/")[-1])], "claim does not match pointer")
        code = binding["element_ids"]
        tests = binding["test_element_ids"]
        require(code and all(elements[item]["role"] != "test" for item in code), "missing implementation")
        require(all(elements[item]["role"] == "test" for item in tests), "invalid test role")
        selectors = [symbols[item] for item in tests]
        private = checks[key]["private_trial_required"]
        trial = checks[key].get("private_trial_id", "")
        require(type(private) is bool and isinstance(trial, str) and private == bool(trial) and (private or selectors)
                and len(selectors) == len(set(selectors)),
                "missing or duplicate checks")
        rows.append(dict(specID=locator["node_id"], revision=revision, specDigest=locator["spec_sha256"],
                         pointer=pointer, criterion=criterion, binding=key, operation=plan["operation"],
                         reportKind=plan["report_kind"], scope="xctest" if selectors else "private_trial",
                         claim=claim, privateTrialRequired=private, privateTrialID=trial, selectors=selectors,
                         symbols=[symbols[item] for item in code], passportDigest=mapping["passport_digest"],
                         planDigest=mapping["plan_digest"], mappingDigest=expected))
    require(covered == set(criteria), "unbound criterion")
    used = {element for b in bindings.values() for element in b["element_ids"] + b["test_element_ids"]}
    require(used == set(elements), "unbound source or selector")
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--validator", required=True, type=Path, help="Prepared FeaturePassport executable")
    args = parser.parse_args()
    rows = []
    for name, (node, expected) in PINS.items():
        rows.extend(verify(ROOT, ROOT / PACKAGE / "Proof" / name, node, expected, args.validator))
    require(len({(row["specID"], row["pointer"]) for row in rows}) == len(rows), "duplicate declaration")
    print(json.dumps(dict(kind="architecture_mapping_v1", trust="provider_reported",
                          admission="not_evaluated", rows=rows), indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TypeError, KeyError, subprocess.CalledProcessError, yaml.YAMLError) as error:
        sys.exit(f"architecture mapping refused: {error}")
