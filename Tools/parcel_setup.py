"""Prepare one parcel candidate from reviewed inputs. Never update the checkout."""

import argparse
from hashlib import sha256
import json
from pathlib import Path
import re
import shutil

import yaml


ROOT = Path(__file__).resolve().parents[1]
BASE = Path("Examples/Dispatch")
CLIENT = Path("Examples/ParcelProof")
NODE = Path(".specgraph-workspace/specs/nodes/SPECLINK-SPEC-0050.yaml")
DOMAIN = CLIENT / "Ontology/package.yaml"
LABEL = CLIENT / "Sources/ParcelKit/Label.swift"
TEST = CLIENT / "Tests/ParcelChecks/LabelTests.swift"
# The mapping pins the plan, which pins the passport. No candidate pins are inputs.
PINS = {
    BASE / "mapping.json": "a6824203c21406eadfd0fbd4e1101c83ae59b7fa4519e5df17121cf7a94309c3",
    NODE: "a4801614acc53b780766c935c4f795270242f206ef48fccdd4bbdd7f6411386f",
    DOMAIN: "af1858ae31b87bde64d5ad39eb9d3faea0dbce5d83468c22b9424e1f837ff0f0",
    LABEL: "3b3b681f32cd7081881dcfb09926864af5595d770619da867d08639173873245",
    TEST: "6e7a3b775a4c8cc63d1e2b6034ed5fb211caf8067a0ab7f24df1b7632ec2788e",
}
# The only new owner and port for this profile. No existing identity is an argument.
OWNER = dict(element="prepare", name="binding", code=29)
PORT = dict(capability="template.read", name="templates", interface="TemplateReading")


def digest(raw):
    return "sha256:" + sha256(raw).hexdigest()


def encode(value):
    return (json.dumps(value, indent=2) + "\n").encode()


def one(items, label):
    matches = list(items)
    if len(matches) != 1:
        raise ValueError(f"{label}: expected one match, got {len(matches)}")
    return matches[0]


def owner_type(source, namespace):
    member = re.escape(OWNER["name"])
    marker = rf"@SpecObject\({namespace}\.{member}\)\nstruct (\w+):"
    return one(re.findall(marker, source), "owner")


def account(passport, mapping, node, domain):
    spec = passport["spec"]
    inventory = {passport["metadata"]["passport_id"], passport["metadata"]["feature_id"], node["id"]}
    inventory.update(row["id"] for row in node["specification"]["bdd_scenarios"])
    inventory.update(row["id"] for row in spec["intent"]["acceptance_criteria"])
    for rows in (spec["implementation"]["elements"], spec["implementation"]["bindings"], spec["evidence"]["probes"]):
        inventory.update(row["id"] for row in rows)
    inventory.update(domain["relations"])
    for site in [mapping["site"], *mapping["obligations"]]:
        inventory.update((site["name"], site["code"]))
    if not inventory or not all(inventory):
        raise ValueError("missing original identity")
    fields = [*OWNER.values(), *PORT.values()]
    copied = [value for value in fields if value in inventory]
    if copied:
        raise ValueError(f"new parcel declaration reuses an existing ID: {copied}")
    return dict(inventory_size=len(inventory), new_binding_fields=len(fields), copied_existing_ids=len(copied))


def build(root):
    def pinned(path, expected):
        file = root / path
        raw = file.read_bytes()
        if file.resolve() != file or digest(raw) != expected:
            raise ValueError(f"stale or aliased input: {path}")
        return raw

    raw = {path: pinned(path, "sha256:" + pin) for path, pin in PINS.items()}
    inherited = {"mapping.json": raw[BASE / "mapping.json"]}
    mapping = json.loads(inherited["mapping.json"])
    client = mapping["client"]
    inherited["plan.json"] = pinned(BASE / "plan.json", client["planDigest"])
    plan = json.loads(inherited["plan.json"])
    inherited["passport.json"] = pinned(BASE / "passport.json", plan["passport_digest"])
    passport = json.loads(inherited["passport.json"])
    node = yaml.safe_load(raw[NODE])
    domain = yaml.safe_load(raw[DOMAIN])["spec"]
    counts = account(passport, mapping, node, domain)
    implementation = passport["spec"]["implementation"]
    binding = one(implementation["bindings"], "passport binding")
    elements = implementation["elements"]
    source = raw[LABEL].decode()
    entry = str(LABEL.relative_to(CLIENT))
    revision = digest(raw[LABEL])
    for element in elements:
        anchor = one(element["anchors"], element["id"])
        if anchor["path"] != entry or anchor["revision"] != client["revision"]:
            raise ValueError("stale Dispatch anchor")
        anchor["revision"] = revision

    relations = domain["relations"]
    # This profile explicitly pairs three observations with the selector, renderer
    # and composer. Swift types alone cannot distinguish the two Service boundaries.
    declarations = []
    for role, actor in (("decision", "Selector"), ("consumer", "Renderer"), ("output", "Composer")):
        relation = one((key for key, row in relations.items() if row["subject"].endswith(actor)), actor)
        selected = client[role]
        element = one((e for e in elements if e["id"] == selected["element"]), role)
        anchor = one(element["anchors"], role)
        symbol = anchor["symbol"]
        value = one(re.findall(rf"^func {re.escape(symbol)}\(.*\) -> (\w+) \{{", source, re.M), symbol)
        declarations.append(dict(relation=relation, element=element["id"], valueType=value,
                                 member=selected["field"], symbol=symbol))

    namespace = re.escape(mapping["namespace"])
    owner = owner_type(source, namespace)
    symbol = owner + ".callAsFunction"
    read = one((r for r in relations.values() if r["subject"].endswith("Binder")), "read")
    selector = one(domain["classes"][read["action"]]["fields"], "read field")
    if source.count("deps." + PORT["name"]) != 1 or source.count("protocol " + PORT["interface"] + ":") != 1:
        raise ValueError("missing or ambiguous read port")
    # A new owner may inherit only an unambiguous common source location.
    location = one({(e["anchors"][0]["repository"], e["anchors"][0]["language"], e["anchors"][0]["module"])
                    for e in elements}, "Swift location")
    location = dict(repository=location[0], language=location[1], module=location[2], path=entry)
    elements.append(dict(id=OWNER["element"], role=OWNER["name"],
                         anchors=[dict(location, symbol=symbol, revision=revision)]))
    binding["element_ids"].append(OWNER["element"])
    plan["passport_digest"] = digest(encode(passport))
    client.update(planDigest=digest(encode(plan)), revision=revision,
                  bind=dict(inputMember=selector, port=PORT, owner=OWNER))

    index = one((i for i, rule in enumerate(node["acceptance"]) if "masked input change" in rule), "criterion")
    scenario = one((row["id"] for row in node["specification"]["bdd_scenarios"]
                    if row["scenario"] == "Detect a changed argument behind the expected word"), "scenario")
    obligation = one(mapping["obligations"], "obligation")
    test = one(re.findall(rf"@Test\(\.verifies\({namespace}\.{re.escape(obligation['name'])}\)\)\nfunc (\w+)\(",
                          raw[TEST].decode()), "reviewed client test")
    proof = dict(node=dict(id=node["id"], digest=digest(raw[NODE]), pointer=f"/acceptance/{index}"),
                 scenario=scenario, ontology=digest(raw[DOMAIN]), passport=plan["passport_digest"],
                 plan=client["planDigest"], mapping=digest(encode(mapping)), source=revision,
                 profile=plan["profile"], target=client["testModule"], test=test, capability=PORT["capability"],
                 declarations=declarations, entry=entry, module=location["module"], criterion=plan["criterion_id"],
                 owner=symbol, role=OWNER["element"], selector=selector, reader=PORT["interface"])
    counts.update(inherited_files=len(inherited), new_binding=client["bind"], role_joins=len(declarations))
    return {"passport.json": passport, "plan.json": plan, "mapping.json": mapping, "Proof.json": proof}, counts


def generate(output, *, compare=True, root=ROOT):
    output = output.resolve()
    if output.is_relative_to(root) or output.exists():
        raise ValueError("use a new directory outside the checkout")
    documents, counts = build(root)
    output.mkdir(parents=True)
    for name, document in documents.items():
        with (output / name).open("xb") as stream:
            stream.write(encode(document))
    if compare:
        changed = [name for name in documents if (output / name).read_bytes() != (root / CLIENT / name).read_bytes()]
        if changed:
            raise ValueError("candidate differs from review: " + ", ".join(changed))
    return dict(counts, generated_files=len(documents), reviewed_matches=len(documents) if compare else 0,
                helper_lines=sum(bool(s.strip()) and not s.lstrip().startswith("#")
                                 for s in Path(__file__).read_text().splitlines()))


def setup_controls(work):
    if work.resolve().is_relative_to(ROOT) or work.exists():
        raise ValueError("use a new external control directory")
    fresh = work / "inputs"
    for name in [*PINS, BASE / "plan.json", BASE / "passport.json"]:
        (fresh / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / name, fresh / name)
    candidate = work / "candidate"
    generate(candidate, compare=False, root=fresh)
    if any(file.read_bytes() != (ROOT / CLIENT / file.name).read_bytes() for file in candidate.iterdir()):
        raise ValueError("setup requires reviewed output as input")

    def reject(call, reason):
        try:
            call()
        except ValueError as error:
            if reason in str(error):
                return
            raise
        raise ValueError(f"setup accepted {reason}")

    reject(lambda: generate(candidate, root=fresh), "new directory")
    source = (fresh / LABEL).read_text()
    namespace = re.escape(json.loads((fresh / BASE / "mapping.json").read_bytes())["namespace"])
    reject(lambda: owner_type(source + source, namespace), "owner: expected one match, got 2")
    for file in (BASE / "plan.json", NODE, DOMAIN, LABEL):
        path = fresh / file
        original = path.read_bytes()
        path.write_bytes(original + b"\n")
        reject(lambda: build(fresh), "stale")
        path.write_bytes(original)
    # A review disagreement must leave the author and review copies separate.
    for file in candidate.iterdir():
        shutil.copyfile(file, fresh / CLIENT / file.name)
    review = fresh / CLIENT / "Proof.json"
    review.write_bytes(review.read_bytes() + b"\n")
    reject(lambda: generate(work / "second", root=fresh), "candidate differs from review: Proof.json")
    return ["clean-start", "existing-output", "ambiguous-owner", "stale-plan", "stale-node", "stale-domain",
            "stale-source", "divergent-review"]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--compare", action="store_true", help="require byte equality with the four reviewed files")
    args = parser.parse_args()
    try:
        print(json.dumps(generate(args.output, compare=args.compare), indent=2))
    except (OSError, ValueError) as error:
        parser.error(str(error))
