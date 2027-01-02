"""Audit generated Swift Testing declarations against independently reviewed inputs."""

import hashlib
import json
from pathlib import Path
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
CONFIG = ROOT / "Examples/PlayerResume/SpecScenarios.json"
TARGET = "GeneratedPlayerTests"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(raw):
    def unique(pairs):
        row = dict(pairs)
        require(len(row) == len(pairs), "duplicate JSON member")
        return row
    return json.loads(raw, object_pairs_hook=unique)


def validate(row):
    # This closed vocabulary accepts literal expectations only. No expressions,
    # implementation references, journals or interpolation of arbitrary Swift.
    expected = row.get("expect")
    require(isinstance(expected, list) and len(expected) == 3, "missing expectation")
    target, argument, verdict = expected
    number = lambda x: type(x) is int and 0 <= x <= 86400000
    require(number(target) and verdict in ("met", "unknown", "violated"), "expected a literal oracle")
    allowed = {"id", "scenario", "step", "expect", "regression"}
    if "number" in row:
        require(number(row["number"]) and argument is None and row["scenario"] == "BOUNDARY",
                "bad numeric example")
        allowed.add("number")
    else:
        require(number(argument) and number(row["saved"]) and
                ("remembered" not in row or number(row["remembered"])), "bad argument")
        require(1 <= len(row["slots"]) <= 2 and
                all(n is None or n == "other" or number(n) for n in row["slots"]), "bad slot")
        allowed.update(["saved", "remembered", "slots"])
    require(set(row) <= allowed and type(row.get("regression", False)) is bool, "unknown example field")


def verify_catalog(review, catalog):
    """Check all joins, including scenarios with no generated example."""
    config_bytes = CONFIG.read_bytes()
    require(sha(config_bytes) == review["configurationSHA256"], "unreviewed scenario mapping")
    config = read(config_bytes)
    outcome, passport, node = config["outcome"], config["passport"], config["node"]
    require(sha((ROOT / node["path"]).read_bytes()) == review["revision"].removeprefix("sha256:") and
            node["digest"] == review["revision"] and node["id"] == review["node"], "unreviewed node")
    raw = (ROOT / outcome["map"]).read_bytes()
    require(outcome["mapDigest"] == "sha256:" + sha(raw), "unreviewed scenario join bytes")
    mapping = read(raw)
    require(mapping["nodeID"] == node["id"] and mapping["nodeDigest"] == node["digest"] and
            mapping["passportID"] == passport["id"] and mapping["passportDigest"] == passport["digest"] and
            catalog["criterion"] == review["criterion"] == passport["criterion"], "different policy source")
    links = mapping["scenarios"]
    require(len({link["id"] for link in links}) == len(links) == len(catalog["rows"]),
            "wrong number of reviewed scenarios")
    for link, actual in zip(links, catalog["rows"]):
        name = link["id"]
        require(name == actual["scenario"]["id"] and
                link["acceptance"] == actual["criterion"]["pointer"] and link["criteria"] == actual["properties"],
                f"{name}: redirected scenario binding")
    # Pinned from the source YAML and mapping, not from the Swift generator.
    # Canonicalize decoded wire values, independent of JSONEncoder key order or escapes.
    canonical = json.dumps(catalog, ensure_ascii=True, allow_nan=False, sort_keys=True, separators=(",", ":"))
    require(sha(canonical.encode("ascii")) == review["catalogSHA256"], "different reviewed address projection")


def inventory(review, catalog):
    verify_catalog(review, catalog)
    by_id = {row["scenario"]["id"]: row for row in catalog["rows"]}
    plan = {}
    for example in review["examples"] + review["unbound"]:
        key = example["id"]
        require(key not in plan and re.fullmatch("[a-z][A-Za-z0-9]*", key), "bad case identity")
        row = by_id["SPECLINK-RESUME-0052-" + example["scenario"]]
        declaration, criterion = row["scenario"], row["criterion"]
        require(declaration["nodeID"] == criterion["nodeID"] == review["node"] and
                declaration["revision"] == criterion["revision"] == review["revision"], "unreviewed revision")
        require(example.get("criterion", review["criterion"]) in row["properties"], "foreign property")
        index = example["step"]
        require(type(index) is int and 2 <= index < len(declaration["steps"]), "missing BDD assertion")
        step = declaration["steps"][index]
        require(step["text"].startswith(("Then ", "And ")), "unsupported assertion")
        state = example.get("status", "planned")
        if example in review["examples"]:
            require(state == "planned", "example has no supported step")
            validate(example)
        else:
            require(state in {"unsupported_step", "missing_binding", "missing_expectation"}, "invalid gap")
        plan[key] = dict(example=example, binding=row, status=state)
    for key, link in review["counterexamples"].items():
        entry = plan[key]
        address = entry["binding"]
        step = address["scenario"]["steps"][entry["example"]["step"]]
        require(address["scenario"]["id"] == link["scenario"] and
                address["criterion"]["pointer"] == link["criterion"] and step["pointer"] == link["step"],
                f"{key}: redirected reviewed counterexample")
        path = ROOT / link["source"]
        expected = link.get("sourceSHA256", review["revision"].removeprefix("sha256:"))
        require(sha(path.read_bytes()) == expected, f"{key}: stale reviewed counterexample")
    return plan


# Independent reader of the narrow output syntax. It consumes the actual
# declarations and checks typed constructor arguments against the input table.
def address(line, address_type):
    raw = line.strip().removesuffix(",")
    require(raw.startswith(address_type + "(") and raw.endswith(")"), "unexpected typed address")
    fields = {}
    data = raw[len(address_type) + 1:-1]
    decoder = json.JSONDecoder()
    while data:
        name, value = data.split(": ", 1)
        require(name not in fields, "duplicate address field")
        fields[name], end = decoder.raw_decode(value)
        data = value[end:]
        require(not data or data.startswith(", "), "unsupported field delimiter")
        data = data[2:]
    return fields


def inspect_example(lines, key, row):
    """Decode the Swift literals back to the wire values. Never evaluate Swift."""
    require(len(lines) == 4 and lines[-1] == "}", f"{key}: missing or extra statement")
    expected, actual, call, _ = lines
    oracle = re.fullmatch(
        r"let expected = Player\.Result\(([0-9]+), (?:\.comparatorOnly|\.play\(([0-9]+)\)), \.(met|unknown|violated)\)",
        expected)
    require(oracle and [int(oracle[1]), int(oracle[2]) if oracle[2] else None, oracle[3]] == row["expect"],
            f"{key}: different literal oracle")
    if "number" in row:
        comparison = re.fullmatch(
            r"let actual = Player\.Result\(([0-9]+), \.comparatorOnly, Player\.compare\(([0-9]+), to: ([0-9]+)\)\)",
            actual)
        require(comparison and list(map(int, comparison.groups())) == [42000, row["number"], 42000],
                f"{key}: different comparator input")
    else:
        resume = re.fullmatch(
            r"let actual = Player\.resume\(saved: ([0-9]+), remembered: (?:\.unknownTime|\.known\(([0-9]+)\)), "
            r"slots: \[([^\]]+)\]\)", actual)
        require(resume and int(resume[1]) == row["saved"] and
                (int(resume[2]) if resume[2] else None) == row.get("remembered"), f"{key}: different player input")
        slots = []
        for token in resume[3].split(", "):
            if token == ".lost":
                slots.append(None)
            elif token == ".other(42000)":
                slots.append("other")
            else:
                value = re.fullmatch(r"\.video\(([0-9]+)\)", token)
                require(value, f"{key}: unexpected slot")
                slots.append(int(value[1]))
        require(slots == row["slots"], f"{key}: different ordered slots")
    record = re.fullmatch(r'try record\("([A-Za-z0-9]+)", criterion, scenario, (\d+), actual, expected\)', call)
    require(record and record[1] == key and int(record[2]) == row["step"], "wrong assertion link")


def first_difference(plan, source):
    segments = source.split("@Test func ")
    require(segments[0].splitlines() == ["import PlayerFixture", "import SwiftProofBindings", "import Testing", ""],
            "unexpected test preamble")
    bodies = {}
    for segment in segments[1:]:
        name, body = segment.split("() throws {\n", 1)
        require(name.startswith("check_") and name[6:] not in bodies, "unexpected or duplicate test")
        bodies[name[6:]] = [line.strip() for line in body.splitlines() if line.strip()]
    missing = []
    for key, item in plan.items():
        if item["status"] != "planned":
            continue
        row = item["binding"]
        if key not in bodies:
            missing.append((key, row["criterion"]["pointer"]))
            continue
        lines = bodies.pop(key)
        criterion, header = lines[:2]
        require(criterion.startswith("let criterion = ") and header.startswith("let scenario = ") and
                header.endswith(", steps: ["), "missing address")
        require(address(criterion.split(" = ", 1)[1], "SwiftCriterionAddress") == row["criterion"],
                "wrong criterion or revision")
        scenario = row["scenario"]
        prefix = header.split(" = ", 1)[1].removesuffix(", steps: [") + ")"
        require(address(prefix, "SwiftScenarioAddress") == {k: v for k, v in scenario.items() if k != "steps"},
                "wrong declaration or revision")
        emitted = lines[2:lines.index("])")]
        for index, step in enumerate(scenario["steps"]):
            if index >= len(emitted) or address(emitted[index], "SwiftStepAddress") != step:
                return scenario["id"], step["pointer"]
        require(len(emitted) == len(scenario["steps"]), "unexpected additional assertion")
        inspect_example(lines[len(emitted) + 3:], key, item["example"])
    require(not bodies and len(missing) <= 1, "extra generated cases or multiple omissions")
    return missing[0] if missing else None
