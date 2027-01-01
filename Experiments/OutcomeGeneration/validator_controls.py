"""Run the host generator against disposable, independently mutated input sets."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

HERE = Path(__file__).resolve().parent
EXPECTED_REJECTIONS = 171


def encoded(value):
    return json.dumps(value, ensure_ascii=False).encode()


def pin(data):
    return "sha256:" + hashlib.sha256(data).hexdigest()


def verify_paths(source, rows, inputs):
    # Check each extension together with its own operation, not just two matching totals.
    digest = pin(b"".join(hashlib.sha256(data).digest() for data in inputs))
    compact = "".join(source.split())
    if compact.count("tryevaluateOutcome(") != len(rows) or compact.count("publicfunc") != len(rows):
        raise ValueError("expected one generated evaluator and one public entry per binding")
    selections = json.loads(inputs[0])
    if any(set(item) != {"profile", "passportDigest"} for item in selections):
        raise ValueError("unexpected fields in valid selections")
    if compact.count("@SpecObject(") != sum(item["command"] == "forwarded" for item in rows):
        raise ValueError("expected one command implementation per forwarded operation")
    for row, passport in zip(rows, inputs[2:], strict=True):
        namespace = "".join(part.capitalize() for part in row["binding"].split("-"))
        device = row["device"]
        argument = "input" if row["shape"] == "request" else ""
        parameter = "_input:Input" if argument else ""
        path = (
            f"enum{namespace}{{",
            f'SpecSite(code:{row["code"]},catalogDigest:"{digest}")',
            f'staticletpassportDigest="{pin(passport)}"',
            f'staticletcriterion="{row["criterion"]}"',
            f'staticletbinding="{row["binding"]}"',
            f'staticletprobe="{row["probe"]}"',
            f'staticletlevel="{row["level"]}"',
            f'letdependencies:{row["owner"]}.Dependencies=PerformDependencies(device:device)',
            f'letowner={row["owner"]}(dependencies)',
            f"letinvoke:@MainActor({device}.Request)throws->{device}.Reply=owner.callAsFunction",
            "returntryevaluateOutcome(request,using:device,site:perform,"
            f'ownerSymbol:"{row["owner"]}.callAsFunction",criterion:criterion,'
            "digest:passportDigest,obligation:outcome,invoke:invoke)",
            f'extension{row["host"]}{{@MainActorpublicfunc{row["member"]}({parameter})throws->Output{{',
            f"let(request,device)=tryprepare({argument})",
            f"letresult=try{namespace}.check(request,using:device)",
            f"letreport:(OutcomeResult<{device}.Reason,{device}.Reply>,{device})throws->Output=Output.init(result:device:)",
            "returntryreport(result,device)",
        )
        command = (
            f'@SpecObject({namespace}.perform)struct{row["owner"]}{{'
            f'@MainActorfunccallAsFunction(_request:{device}.Request)throws->{device}.Reply{{'
            'trydeps.device.perform(request)}}'
        )
        if row["command"] == "forwarded":
            if compact.count(command + path[0]) != 1:
                raise ValueError(f'{row["profile"]}: missing or miswired command')
        elif row["command"] != "custom" or f'struct{row["owner"]}{{' in compact:
            raise ValueError(f'{row["profile"]}: unexpected command body')
        # Keep the test local to the generated declaration. Disallow a swapped owner, host or device.
        body = compact.split(path[0], 1)[-1].split("enum", 1)[0]
        if compact.count(path[0]) != 1 or any(body.count(token) != 1 for token in path[1:]):
            raise ValueError(f'{row["profile"]}: incorrect generated invocation or catalog')


def verify_explanation(description, inputs):
    rules = json.loads(inputs[1])
    if description["schemaVersion"] != 1 or len(description["bindings"]) != len(rules):
        raise ValueError("incomplete explanation")
    digest = pin(b"".join(hashlib.sha256(data).digest() for data in inputs))
    if description["catalogDigest"] != digest:
        raise ValueError("stale explanation")
    for rule, resolved, raw in zip(rules, description["bindings"], inputs[2:], strict=True):
        for key in ("profile", "owner", "device", "host", "member", "shape", "command",
                    "passportID", "criterion", "binding", "probe", "level", "requiredLevel", "event", "roles"):
            if resolved[key] != rule[key]:
                raise ValueError(f'{rule["profile"]}: wrong {key} in explanation')
        if resolved["requiredAttributes"] != rule["attributes"]:
            raise ValueError(f'{rule["profile"]}: wrong probe attributes in explanation')
        if resolved["passportDigest"] != pin(raw):
            raise ValueError(f'{rule["profile"]}: explanation selected a foreign passport')


def renamed_fixture(proof):
    """An independent projection control. No feature identity or Swift name comes from the three clients."""
    document = json.loads((proof / "Printer/passport.json").read_bytes())
    spec = document["spec"]
    identity = "fp.fixture.ventilation"
    document["metadata"].update(passport_id=identity, feature_id="feature.fixture.airflow")
    spec["intent"].update(summary="Observe a fan's outlet after a change to its requested speed.",
                          acceptance_criteria=[dict(id="airflow-target", text="The outlet reaches the requested speed.")])
    adapter = spec["implementation"]
    sensor, = adapter["elements"]
    sensor.update(id="anemometer", role="consumer")
    sensor["anchors"][0].update(module="AirKit", path="Sources/AirKit/DuctSensor.swift", symbol="DuctSensor.observe(_:)")
    site, = adapter["bindings"]
    site.update(id="duct-rotation", acceptance_criteria_ids=["airflow-target"], element_ids=["anemometer"])
    reading, = spec["evidence"]["probes"]
    reading.update(id="air-current", event="duct.speed.measured", element_ids=["anemometer"], attributes=["rpm"])
    raw = encoded(document)
    contract = dict(profile="ventilation", passport="Airflow/passport.json", code=29, passportID=identity,
                    criterion="airflow-target", binding="duct-rotation", probe="air-current",
                    owner="SpinRotor", device="DuctSensor", host="FanPanel", member="adjust", shape="request",
                    command="forwarded", requiredLevel="L7", level="L7", event="duct.speed.measured",
                    attributes=["rpm"], roles={"anemometer": "consumer"})
    selection = dict(profile="ventilation", passportDigest=pin(raw))
    return [encoded([selection]), encoded([contract]), raw]


def check(generator: Path, work: Path) -> int:
    config = (HERE / "bindings.json").read_bytes()
    policy = (HERE / "contracts.json").read_bytes()
    rows, rules = json.loads(config), json.loads(policy)
    passports = [(HERE.parent / item["passport"]).read_bytes() for item in rules]
    original = [config, policy, *passports]
    rejected = set()

    def generate(label, inputs, error=None, *, env=None):
        paths = [work / "selections.json", work / "policy.json",
                 *(work / f"passport-{i}.json" for i in range(len(inputs) - 2))]
        for path, data in zip(paths, inputs, strict=True):
            path.write_bytes(data)
        out = work / (label + ".swift")

        def run(*args):
            return subprocess.run([generator, *args], capture_output=True, text=True, env=env, timeout=30)

        result = run(*paths, out)
        if error:
            if out.exists():
                raise ValueError(f"{label}: invalid configuration wrote generated code")
            explanation = run("--explain", *paths)
            for mode, response in (("generate", result), ("explain", explanation)):
                if response.returncode != 1 or out.exists() or response.stdout or not re.fullmatch(
                        r"OutcomeGenerator: (?:" + error + r")[^\n]*\n", response.stderr):
                    raise ValueError(f"{label} ({mode}): expected {error}, exit 1 and no output; "
                                     f"got {response.returncode}: {response.stderr[-500:]}")
            if result.stderr != explanation.stderr or label in rejected:
                raise ValueError(f"{label}: inconsistent diagnostic or repeated refusal")
            rejected.add(label)
            return
        if result.returncode or not out.is_file() or not out.stat().st_size:
            raise ValueError(f"{label}: generator failed on valid inputs: {result.stderr[-500:]}")
        source = out.read_text()
        verify_paths(source, json.loads(inputs[1]), inputs)
        explanation = run("--explain", *paths)
        if explanation.returncode or explanation.stderr or not explanation.stdout:
            raise ValueError(f"{label}: failed to explain a valid adapter: {explanation.stderr[-500:]}")
        description = json.loads(explanation.stdout)
        verify_explanation(description, inputs)
        return source

    generate("baseline", original)
    # The approved adapters may change without restoring any Swift detail to the selector.
    aliases = [dict(profile="north", owner="NorthCommand", device="NorthDevice", host="NorthAction", member="enter"),
               dict(profile="south", owner="SouthCommand", device="SouthDevice", host="SouthAction", member="start")]
    renamed = [dict(rule, **alias) for rule, alias in zip(rules, aliases, strict=True)]
    selected = [dict(row, profile=alias["profile"]) for row, alias in zip(rows, aliases, strict=True)]
    projection = generate("renamed", [encoded(selected), encoded(renamed), *passports])
    generate("one-bound", [encoded([rows[1]]), encoded([rules[1]]), passports[1]])
    generate("unordered-selection", [encoded(rows[::-1]), policy, *passports])

    # Change only the ownership of each command. An external custom command still gets a checked entry.
    for index, rule in enumerate(rules):
        custom = rules.copy()
        custom[index] = dict(rule, command="custom")
        generate("custom-" + rule["profile"], [config, encoded(custom), *passports])

    proof = HERE / "Proof"
    generate("independent-profile", renamed_fixture(proof))
    extra = json.loads((proof / "bindings.json").read_bytes())
    additional = json.loads((proof / "contracts.json").read_bytes())
    evidence = [(proof / item["passport"]).read_bytes() for item in additional]
    combined = [*extra, *rows[::-1]]
    reviewed = [*rules, *additional]
    records = [*passports, *evidence]
    generate("three-operations", [encoded(combined), encoded(reviewed), *records])
    # All three owners, types, selectors and passport bytes remain valid. Only one policy reference crosses.
    for index, rule in enumerate(reviewed):
        neighbor = reviewed[(index + 1) % len(reviewed)]
        for field, reason in (("binding", "binding"), ("criterion", "criterion"), ("probe", "probe")):
            crossed = reviewed.copy()
            crossed[index] = dict(rule, **{field: neighbor[field]})
            error = "Unsafe or duplicate" if field == "binding" and index == len(reviewed) - 1 else f"Expected exactly one {reason}"
            generate(f'crossed-{rule["profile"]}-{field}', [encoded(combined), encoded(crossed), *records], error)

    trees = (HERE / "Sources/OutcomeGenerator", HERE.parents[1] / "Sources/OutcomeCommand")
    generator_source = "\n".join(path.read_text() for tree in trees for path in tree.rglob("*.swift"))
    if re.search(r'"(?:gate|resume|gate-binding|resume-position|TicketGate|PlayerResume)"', generator_source):
        raise ValueError("domain branch in shared generator")
    for name in ("Admit", "AdmitAction", "TicketRequest", "AdmitReport", "TicketDevice", "AdmitCommand",
                 "VideoDevice", "VideoRequest", "Player", "Resume", "VideoReason"):
        if re.search(rf"\b{name}\b", generator_source + "\n" + projection):
            raise ValueError(f"hard-coded domain symbol in generic path: {name}")

    def reject(label, index, *, selection=None, contract=None, error):
        selected, declared = dict(rows[index]), dict(rules[index])
        for item, changes in ((selected, selection), (declared, contract)):
            for field, value in (changes or {}).items():
                if value is ...:
                    del item[field]
                else:
                    item[field] = value
        bindings, contracts = rows.copy(), rules.copy()
        bindings[index], contracts[index] = selected, declared
        generate(label, [encoded(bindings), encoded(contracts), *passports], error)

    # Even a matching value must be refused when the selector attempts to supply policy.
    for field, value in rules[1].items():
        if field != "profile":
            reject("override-" + field, 1, selection={field: value}, error="Unsupported or missing")
    reject("select-custom", 0, selection={"command": "custom"}, error="Unsupported or missing")

    for label, index, changes in (
        ("old-digest", 0, {"passportDigest": "sha256:" + "0" * 64}),
        ("decision", 0, {"probe": "demo.gate.choose"}),
        ("controller", 0, {"probe": "demo.gate.drive"}),
        ("foreign-passport", 0, {"passportDigest": rows[1]["passportDigest"]}),
        ("play-argument", 1, {"probe": "play"}),
        ("foreign-criterion", 1, {"criterion": rules[0]["criterion"]}),
        ("silent-criterion", 1, {"criterion": "player.resume.handles-expired-token"}),
        ("foreign-binding", 0, {"binding": rules[1]["binding"]}),
        ("repeated-profile", 1, {"profile": rows[0]["profile"]}),
        ("namespace-field", 0, {"namespace": "Injected"}),
        ("external-path", 1, {"path": "../passport.json"}),
        ("old-admit-owner", 0, {"owner": "Admit"}),
        ("unreviewed-command", 0, {"owner": "AlternateCommand"}),
        ("unreviewed-provider", 0, {"device": "CompatibleTicketDevice"}),
        ("resume-owner-substitution", 1, {"owner": "UnreviewedPlayer"}),
        ("resume-device-substitution", 1, {"device": "OtherDisplay"}),
        ("entry-alias", 0, {"owner": "AdmitAction"}),
        ("device-entry-alias", 0, {"device": "AdmitReport"}),
        ("foreign-profile", 0, {"profile": "public"}),
        ("missing-selector", 0, {"profile": ...}),
        ("missing-digest", 0, {"passportDigest": ...}),
        ("changed-host", 0, {"host": "OtherHost"}),
        ("changed-member", 1, {"member": "play"}),
        ("changed-shape", 0, {"shape": "bound"}),
        ("arbitrary-entry-name", 0, {"export": "Permit"}),
    ):
        field, = changes
        if field == "passportDigest" and changes[field] is not ...:
            error = "Stale passport digest"
        elif field == "profile" and changes[field] is not ...:
            error = "Expected exactly one profile"
        else:
            error = "Unsupported or missing"
        reject(label, index, selection=changes, error=error)
    for index, value in ((0, False), (0, 1), (0, "true"), (1, True), (1, None), (1, False)):
        reject(f"obsolete-export-{index}-{value!r}", index, selection={"exportAdmit": value},
               error="Unsupported or missing")
    for field in ("member", "shape", "owner", "device", "host", "command"):
        reject("missing-" + field, 1, contract={field: ...}, error="Unsupported or missing")

    reject("non-command", 0, contract={"command": 1}, error="Invalid outcome declaration type")
    reject("absent-access", 0, contract={"command": None}, error="Invalid outcome declaration type")
    reject("null-host", 1, contract={"host": None}, error="Invalid outcome declaration type")
    reject("numeric-member", 1, contract={"member": 1}, error="Invalid outcome declaration type")
    reject("boolean-code", 0, contract={"code": True}, error="Invalid outcome declaration type")
    reject("non-string-profile", 0, selection={"profile": False}, error="Invalid outcome declaration type")
    reject("null-pin", 0, selection={"passportDigest": None}, error="Invalid outcome declaration type")

    # Exercise the generator safety checks on real contracts with valid selections.
    for label, index, changes in (
        ("injected-site", 0, {"owner": "Gate {}\nimport Darwin"}),
        ("reserved-type", 0, {"device": "Self"}),
        ("aliased-type", 1, {"device": rules[0]["device"]}),
        ("name-shadows-site", 1, {"owner": "GateBinding"}),
        ("non-ascii-type", 0, {"owner": "TícketGate"}),
        ("title-prefix", 0, {"owner": "badName"}),
        ("trailing-newline", 0, {"owner": "Gate\n"}),
        ("injected-host", 0, {"host": "Action {} //"}),
        ("host-is-command", 0, {"host": rules[0]["owner"]}),
        ("foreign-host", 0, {"host": rules[1]["host"]}),
        ("host-is-site", 1, {"host": "ResumePosition"}),
        ("entry-injection", 1, {"member": "resume() {} //"}),
        ("entry-dot", 1, {"member": "video.resume"}),
        ("entry-newline", 1, {"member": "resume\n"}),
        ("entry-keyword", 1, {"member": "init"}),
        ("entry-preparation", 1, {"member": "prepare"}),
        ("entry-recursion", 1, {"member": "check"}),
        ("entry-perform", 1, {"member": "perform"}),
        ("member-collision", 1, {"member": "class"}),
        ("foreign-syntax", 0, {"member": "`class`"}),
        ("invalid-shape", 1, {"shape": "replay"}),
        ("command-injection", 0, {"command": "forwarded {} //"}),
        ("unknown-command", 1, {"command": "automatic"}),
        ("missing-command-source", 1, {"command": ""}),
        ("unsafe-command", 0, {"command": " forwarded "}),
        ("device-as-client-input", 0, {"device": "Input"}),
        ("host-as-report", 1, {"host": "Output"}),
        ("injected-binding", 0, {"binding": "gate {}\nimport Darwin"}),
    ):
        if "binding" in changes:
            error = "Expected an ASCII"
        elif {"shape", "member", "command"} & changes.keys():
            error = "Unsupported adapter"
        else:
            error = "Unsafe or duplicate"
        reject(label, index, contract=changes, error=error)

    for label, changes in (
        ("zero-code", {"code": 0}),
        ("reserved-field", {"passportDigest": rows[1]["passportDigest"]}),
        ("duplicate-code", {"code": rules[0]["code"]}),
        ("duplicate-id", {"passportID": rules[0]["passportID"]}),
        ("duplicate-path", {"passport": rules[0]["passport"]}),
        ("case-path", {"passport": rules[0]["passport"].lower()}),
        ("traversal", {"passport": "../PlayerResume/passport.json"}),
        ("nested-path", {"passport": "Data/PlayerResume/passport.json"}),
        ("external-passport", {"passport": "/PlayerResume/passport.json"}),
        ("missing-role-list", {"roles": ...}),
        ("empty-roles", {"roles": {}}),
        ("substituted-policy", {"roles": {"record": "consumer", "present": "observer"}}),
        ("substituted-event", {"event": "player.play.received"}),
        ("promoted-probe", {"level": "L8"}),
        ("lowered-target", {"requiredLevel": "L7"}),
        ("false-attribute", {"attributes": ["play_receipt"]}),
        ("policy-export", {"exportAdmit": True}),
        ("unreviewed-path", {"sourcePath": "/tmp/Proxy.swift"}),
    ):
        field, = changes
        if field not in rules[1] or changes[field] is ...:
            error = "Unsupported or missing"
        elif field in ("passport", "code", "passportID"):
            error = "Invalid or duplicate"
        else:
            error = "Wrong evidence|Wrong effect role"
        reject(label, 1, contract=changes, error=error)

    reject("stolen-role-list", 0, contract={"roles": rules[1]["roles"]}, error="Wrong evidence")
    reject("missing-recorder", 1, contract={"roles": {"present": "observer"}}, error="Wrong evidence")
    reject("evidence-injection", 1, contract={"probe": "malformed\\probe"}, error="Contract mismatch")
    reject("criterion-injection", 0, contract={"criterion": "a} //"}, error="Contract mismatch")
    reject("conflicting-command", 0, contract={"owner": rules[1]["owner"], "command": "custom"},
           error="Unsafe or duplicate")
    reject("foreign-policy-id", 0, contract={"passportID": "fp.demo.other"}, error="Foreign passport")
    reject("lowered-site-level", 0, contract={"requiredLevel": "L5"}, error="Wrong evidence")
    reject("unexpected-gate-event", 0, contract={"event": "player.first-frame.presented"}, error="Wrong evidence")
    reject("repeated-attribute", 0, contract={"attributes": ["gate_state", "gate_state"]}, error="Wrong evidence")
    for label, index, changes in (
        ("confirmed-decision", 0, {"probe": "demo.gate.choose"}),
        ("confirmed-controller", 0, {"probe": "demo.gate.drive"}),
        ("confirmed-play", 1, {"probe": "play"}),
        ("confirmed-resume", 1, {"probe": "resume"}),
        ("foreign-real-binding", 0, {"binding": "print-delivery"}),
        ("confirmed-criterion", 1, {"criterion": "player.resume.handles-expired-token"}),
    ):
        reject(label, index, contract=changes,
               error="Expected exactly one binding" if "binding" in changes else "Expected a required|Wrong evidence")

    # A duplicate key must not disappear during decoding, even with an escaped spelling.
    for index, name in enumerate(("binding", "contract")):
        inputs = original.copy()
        inputs[index] = inputs[index].replace(b'"profile":', b'"pr\\u006ffile":"gate","profile":', 1)
        generate("duplicate-" + name, inputs, "Duplicate JSON member")
    generate("repeated-contract", [config, encoded([rules[0], rules[0]]), *passports], "Expected one binding")
    generate("empty-policy", [config, b"[]", *passports], "Unsupported or missing")
    generate("repeated-policy-keys", [config, policy.replace(b'"command":', b'"command":"custom","command":', 1),
                                      *passports], "Duplicate JSON member")
    generate("empty-selections", [b"[]", policy, *passports], "Unsupported or missing")
    generate("swapped-passports", [config, policy, *reversed(passports)], "Stale passport digest")
    generate("missing-passport", original[:-1], "Expected one binding")
    generate("extra-passport", [*original, passports[0]], "Expected one binding")
    generate("swapped-profiles", [encoded([dict(rows[0], profile="resume"), dict(rows[1], profile="gate")]),
                                  policy, *passports], "Stale passport digest")
    generate("crossed-inputs", [encoded([dict(rows[0], passportDigest=rows[1]["passportDigest"]),
                                       dict(rows[1], passportDigest=rows[0]["passportDigest"])]),
                                policy, *reversed(passports)], "Foreign passport")

    generate("stale-plan", original, "contracts changed after planning",
             env=dict(os.environ, OUTCOME_PLUGIN_CONTRACTS="stale"))
    schema_error = "Invalid FeaturePassport|Expected exactly one|Expected a required|Wrong evidence|Wrong effect role"

    def reject_passport(label, index, document, changes=None, error=schema_error):
        data = encoded(document)
        selections, policies = rows.copy(), rules.copy()
        selections[index] = dict(rows[index], passportDigest=pin(data))
        policies[index] = dict(rules[index], **(changes or {}))
        documents = passports.copy()
        documents[index] = data
        generate(label, [encoded(selections), encoded(policies), *documents], error)

    # Rename the real binding in the contract and passport and re-pin the document.
    for label, identifier in (
        ("dot", "resume.position"), ("empty", "resume--position"), ("uppercase", "Resume-position"),
        ("prefix", "-resume-position"), ("suffix", "resume-position-"), ("digit", "resume-1position"),
        ("reserved", "self"), ("collision", rules[0]["binding"]), ("type-collision", "video-device"),
    ):
        document = json.loads(passports[1])
        document["spec"]["implementation"]["bindings"][0]["id"] = identifier
        reject_passport(label, 1, document, dict(binding=identifier), "Expected an ASCII|Unsafe or duplicate")

    def first_frame(spec):
        return next(item for item in spec["evidence"]["probes"] if item["id"] == rules[1]["probe"])

    def swap_role(spec):
        record = next(item for item in spec["implementation"]["elements"] if item["role"] == "recorder")
        record["role"] = "consumer"

    for label, change in (
        ("invalid-schema", lambda spec: spec.pop("privacy")),
        ("duplicate-probe", lambda spec: spec["evidence"]["probes"].append(first_frame(spec))),
        ("lost-recorder", lambda spec: first_frame(spec).update(element_ids=["present"])),
        ("optional", lambda spec: first_frame(spec).update(required=False)),
        ("level-promotion", lambda spec: first_frame(spec).update(level="L8")),
        ("target-downgrade", lambda spec: spec["evidence"].update(required_level="L7")),
        ("recorder-as-input", swap_role),
        ("foreign-event", lambda spec: first_frame(spec).update(event="player.play.received")),
        ("duplicate-source", lambda spec: first_frame(spec).update(element_ids=["present", "record", "record"])),
        ("wire-alias", lambda spec: first_frame(spec).update(element_ids=["present"], elementIds=["present", "record"])),
        ("required-alias", lambda spec: spec["evidence"].update(required_level="L7", requiredLevel="L8")),
        ("ambiguous-passport-binding", lambda spec: spec["implementation"]["bindings"].append(spec["implementation"]["bindings"][0])),
        ("unbound-probe", lambda spec: spec["implementation"]["bindings"][0]["element_ids"].remove("present")),
        ("wrong-criterion", lambda spec: spec["implementation"]["bindings"][0].update(
            acceptance_criteria_ids=["player.resume.handles-expired-token"])),
    ):
        document = json.loads(passports[1])
        change(document["spec"])
        reject_passport(label, 1, document)

    # Keep each passport valid and its ID, criterion and digest intact. Only the selected
    # effect is replaced with a different probe already declared in that same passport.
    for index, rule in enumerate(rules):
        document = json.loads(passports[index])
        probes = document["spec"]["evidence"]["probes"]
        selected = next(item for item in probes if item["id"] == rule["probe"])
        alternative = next(item for item in probes if item["id"] != rule["probe"])
        selected["element_ids"] = alternative["element_ids"]
        reject_passport("substitute-effect-" + rule["profile"], index, document)

    # Exercise duplicate-member detection inside a re-pinned passport as well.
    repeated = passports[1].replace(b'"required_level":', b'"required_level":"L8","required_level":', 1)
    generate("duplicate-passport", [encoded([rows[0], dict(rows[1], passportDigest=pin(repeated))]),
                                    policy, passports[0], repeated], "Duplicate JSON member")
    gate = json.loads(passports[0])
    state = next(item for item in gate["spec"]["evidence"]["probes"] if item["id"] == rules[0]["probe"])
    state["attributes"].remove("gate_state")
    reject_passport("missing-state", 0, gate)
    if len(rejected) != EXPECTED_REJECTIONS:
        raise ValueError(f"incomplete generator mutation inventory: {len(rejected)}")
    return len(rejected)
