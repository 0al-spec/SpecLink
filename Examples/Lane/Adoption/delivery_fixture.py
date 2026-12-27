"""Build a synthetic local passport and pin one ticket before the kiosk sends it."""

import hashlib
import json
import uuid


def sha256(path):
    return "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest()


def prepare(folder, source, executable):
    folder.mkdir()
    # The local fixture identifies its staged source by content.
    revision = hashlib.sha256(source.read_bytes()).hexdigest()
    chain = [
        ("decision", "allocate", "chooseLane", ["job", "choice", "code"]),
        ("send", "enqueue", "main", ["argument", "dispatch", "address", "generation", "accepted", "code"]),
        ("read", "dequeue", "Display.receive", ["dispatch", "address", "generation", "read", "code", "discard", "filter"]),
        ("entry", "receive", "Display.apply", ["read", "receiver", "code"]),
        ("effect", "display", "Display.lanes", ["write", "refusal"]),
    ]
    roles, elements, probes = {}, [], []
    for role, name, symbol, attributes in chain:
        roles[role] = dict(element=name, probe=f"kiosk.{name}")
        anchor = dict(repository="Lane", revision=revision, language="swift", module="DeliveryTrial",
                      path="Sources/DeliveryTrial/DeliveryTrial.swift", symbol="DeliveryTrial." + symbol)
        item = dict(id=name, role=role, anchors=[anchor])
        if elements:
            item["uses"] = [dict(element_id=elements[-1]["id"], relation="consumes")]
        elements.append(item)
        probes.append(dict(id=roles[role]["probe"], event="fp.feature.code_path.executed", level="L6",
                           required=True, element_ids=[name], required_runtime_fields=["operation_id", "invocation_id"],
                           attributes=attributes))
    obligation = dict(id="show-lane", text="The assigned display writes the chosen lane once.")
    binding = dict(id="kiosk-display", acceptance_criteria_ids=[obligation["id"]],
                   element_ids=[element["id"] for element in elements])
    passport = dict(
        artifact_kind="feature_passport", schema_version=1,
        metadata=dict(passport_id="fp.lane.kiosk", feature_id="feature.lane.kiosk",
                      version="0.1.0", status="draft", issuer="fixture"),
        spec=dict(
            intent=dict(summary="Display a visitor's lane.", acceptance_criteria=[obligation]),
            implementation=dict(repositories=[dict(name="Lane")], elements=elements, bindings=[binding]),
            evidence=dict(required_level="L6", probes=probes),
            privacy=dict(pii_allowed=False, retention_days=1, raw_payload_storage=False)))
    document = folder / "passport.json"
    document.write_text(json.dumps(passport, indent=2) + "\n")
    run, operation, job, dispatch, receiver = [str(uuid.uuid4()).upper() for _ in range(5)]
    plan = dict(profile="receiver_write_v1", scope="observed_use", mapping="local", roles=roles,
                binding=binding["id"], criterion=obligation["id"], revision=revision,
                passportDigest=sha256(document), artifactDigest=sha256(executable),
                run=run, operation=operation, codes=[1, 2],
                jobs=[dict(id=job, dispatch=dispatch, receiver=receiver, generation=1, policy={"oneWrite": {}})])
    request = folder / "plan.json"
    request.write_text(json.dumps(plan, indent=2) + "\n")
    return (document, request, sha256(request)), (run, operation, job, dispatch, receiver)
