"""Synthetic process controls. They never enter the PlayerResume archive."""
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
from uuid import UUID, uuid4

from pilot import digest, encoded, read, require, unique_object


def project(contract, file):
    """Reconstruct the public explanation from the reviewed names and the actual passport joins."""
    passport = read(file)
    spec = passport["spec"]
    implementation, evidence = spec["implementation"], spec["evidence"]

    def selected(items, key):
        match, = (item for item in items if item["id"] == contract[key])
        return match

    criterion = selected(spec["intent"]["acceptance_criteria"], "criterion")
    binding = selected(implementation["bindings"], "binding")
    probe = selected(evidence["probes"], "probe")
    effects = probe["element_ids"]
    require(binding["acceptance_criteria_ids"] == [criterion["id"]] and probe["required"] is True
            and set(effects) <= set(binding["element_ids"])
            and set(contract["attributes"]) <= set(probe.get("attributes", [])), "unbound explanation")
    roles = {element["id"]: element["role"] for element in implementation["elements"] if element["id"] in effects}
    facts = dict(passportID=passport["metadata"]["passport_id"], requiredLevel=evidence["required_level"],
                 roles=roles, level=probe["level"], event=probe["event"])
    require(all(contract[key] == value for key, value in facts.items()), "effect projection drift")
    row = dict(contract)
    del row["passport"]
    attributes = row.pop("attributes")
    namespace = "".join(token.capitalize() for token in binding["id"].split("-"))
    owner, device, host = row["owner"], row["device"], row["host"]
    annotation = f"@SpecObject({namespace}.perform)"
    supplies = [host + (".prepare()" if row["shape"] == "bound" else ".prepare(_:)"),
                *[device + "." + method for method in ("scope(for:)", "availability(_:)", "expected(_:)",
                                                       "perform(_:)", "observe(_:)", "compare(_:_:)")],
                host + ".Output.init(result:device:)"]
    if row["command"] == "custom":
        supplies.append(f"{annotation} {owner}.callAsFunction(_:)")
    return dict(row, namespace=namespace, annotation=annotation, symbol=owner + ".callAsFunction",
                request=device + ".Request", reply=device + ".Reply", output=host + ".Output",
                result=f"OutcomeResult<{device}.Reason, {device}.Reply>", authorSupplies=supplies,
                passportDigest="sha256:" + digest(file), requiredAttributes=attributes)


def explain(generator, root, scratch, *, assets=None):
    """Check stdout alone, twice, before comparing the explanation with emitted Swift."""
    from validator_controls import verify_paths

    policy = root / "contracts.json"
    bindings = root / "bindings.json"
    assets = root.parent if assets is None else assets
    rows = read(policy)
    require(rows and all(len(row) == 18 for row in rows), "unexpected reviewed field count")
    files = []
    for row in rows:
        name = row["passport"]
        require(name in ("TicketGate/passport.json", "PlayerResume/passport.json", "Printer/passport.json"),
                "unexpected explanation input")
        path = assets / name
        require(path.resolve(strict=True) == path, "external explanation input")
        files.append(path)
    inputs = [bindings, policy, *files]
    payload = [file.read_bytes() for file in inputs]
    projection = [project(row, file) for row, file in zip(rows, files, strict=True)]
    selections = read(bindings)
    expected_pins = {row["profile"]: row["passportDigest"] for row in projection}
    require(len(selections) == len(expected_pins) == len(rows)
            and all(set(row) == {"profile", "passportDigest"} for row in selections)
            and {row["profile"]: row["passportDigest"] for row in selections} == expected_pins, "explanation pin drift")
    identity = hashlib.sha256(b"".join(hashlib.sha256(data).digest() for data in payload)).hexdigest()
    expected = dict(schemaVersion=1, catalogDigest="sha256:" + identity, bindings=projection,
                    limits=dict(authority="provider_reported", admission="not_evaluated",
                                types="swift_compiler", observer="trusted_adapter"))
    scratch.mkdir(mode=0o700)
    command = [generator, "--explain", *inputs]
    outputs = []
    for _ in range(2):
        result = subprocess.run(command, cwd=scratch, timeout=20, check=True, capture_output=True)
        require(not result.stderr and result.stdout.endswith(b"\n") and not any(scratch.iterdir()),
                "explanation must only emit JSON to stdout")
        outputs.append(result.stdout)
    require(outputs[0] == outputs[1] and b"\n  " in outputs[0], "unstable or unreadable explanation bytes")
    parsed = json.loads(outputs[0], object_pairs_hook=unique_object)
    require(encoded(parsed) == encoded(expected), "explanation disagrees with reviewed inputs")
    # Separate generation; explanation cannot itself publish a Swift file.
    product = scratch / "Outcome.generated.swift"
    subprocess.run([generator, *inputs, product], cwd=scratch, check=True, timeout=20)
    source = product.read_text()
    verify_paths(source, rows, payload)
    for site in parsed["bindings"]:
        owner = f'{site["annotation"]}\nstruct {site["owner"]} {{'
        require(source.count(owner) == int(site["command"] == "forwarded"), "wrong command origin")
    require([file.read_bytes() for file in inputs] == payload, "generator changed explanation inputs")
    return parsed


def reject_stale(demo, generator, area, verify_catalog, contracts, pins) -> list[str]:
    # Either input may change without changing the decoded rows. Both must invalidate the old catalog.
    here = Path(__file__).resolve().parent
    config, policy = here / "bindings.json", here / "contracts.json"
    passports = [here.parent / row["passport"] for row in json.loads(policy.read_bytes())]
    if hashlib.sha256(policy.read_bytes()).hexdigest() != contracts:
        raise ValueError("contracts changed before stale catalog control")
    refused = []
    for original in (config, policy):
        changed = area / original.name
        changed.write_bytes(original.read_bytes() + b"\n")
        bindings = changed if original == config else config
        rules = changed if original == policy else policy
        if original == policy:
            # The planned policy bytes precede formatting. Neither mode may publish a stale plan.
            env = dict(os.environ, OUTCOME_PLUGIN_CONTRACTS=base64.b64encode(policy.read_bytes()).decode())
            missing = area / "stale.swift"
            expected = b"OutcomeGenerator: contracts changed after planning; refresh the SwiftPM build plan\n"
            for command in ([generator, "--explain", bindings, rules, *passports],
                            [generator, bindings, rules, *passports, missing]):
                reply = subprocess.run(command, cwd=area, capture_output=True, env=env, timeout=15)
                require(reply.returncode == 1 and not reply.stdout and reply.stderr == expected and not missing.exists(),
                        "stale build plan accepted or published output")
        output = area / (original.stem + "-reformatted.swift")
        subprocess.run([generator, bindings, rules, *passports, output], check=True, timeout=15)
        if not output.is_file() or not output.stat().st_size:
            raise ValueError(f"expected successful generation after reformatting {original.name}")
        try:
            verify_catalog(demo, hashlib.sha256(bindings.read_bytes()).hexdigest(),
                           hashlib.sha256(rules.read_bytes()).hexdigest(), pins)
        except ValueError as error:
            if "stale OutcomeDemo catalog" in str(error):
                refused.append(original.name)
                continue
            raise
        raise ValueError(f"accepted a demo built for different {original.name} bytes")
    return refused


def uid():
    return str(uuid4())


def recording(request):
    operation, call = uid(), uid()
    samples = []
    for point, code in (("decision", 42000), ("input", 42000), ("output", 1)):
        event = dict(operation=operation, call=call, event=uid(), point=point, code=code)
        if samples:
            event["after"] = samples[-1]["event"]
        samples.append(event)
    frame = dict(operation=operation, slot="first", media="clip-a", positionMS=42000, presentedTime=1.0)
    later = dict(frame, slot="later", presentedTime=2.0)
    return dict(request, operation=operation, session=uid(), source="api", calls=1, entryMS=42000,
                handoff="linked", samples=samples, frame=frame, later=later)


def check(demo, barrier):
    request = dict(run=uid(), activation=uid(), build="A", enabled=True, attempt=uid(),
                   media="clip-a", apiMS=42000, mode="normal", prior=None)
    journal = recording(request)
    # A complete second attempt has the same target, command, receipt and displayed media.
    other = recording(dict(request, attempt=uid()))
    operation, samples, frame, later = (journal[key] for key in ("operation", "samples", "frame", "later"))
    checks = {
        "valid": journal,
        "foreignFirst": dict(journal, frame=dict(frame, operation=uid())),
        "foreignLater": dict(journal, later=dict(later, operation=uid())),
        "wrongSlot": dict(journal, frame=later),
        "foreignActivation": dict(journal, activation=uid()),
        "foreignAttempt": dict(journal, attempt=uid()),
        "repeatedEvent": dict(journal, samples=[*samples[:2], dict(samples[2], event=samples[1]["event"])]),
        "reversedTime": dict(journal, later=dict(later, presentedTime=0.5)),
        "disabledWithFrame": dict(request, enabled=False, operation=operation, session=uid(),
                                  source="disabled", calls=0, samples=[], frame=frame),
        "laterOnly": {key: value for key, value in journal.items() if key != "frame"},
        "foreignInvocation": other,
        "foreignBuild": dict(journal, build="B"),
        "foreignRun": dict(journal, run=uid()),
        "aliasedSession": dict(journal, session=operation),
        "crossedSamples": dict(journal, samples=[samples[0], *other["samples"][1:]]),
        "wrongLaunch": dict(journal, launch=uid()),
        "missingLaunch": journal,
        "replayLaunch": journal,
    }
    launches = set()
    captured = None
    for name, observation in checks.items():
        plan = dict(request, enabled=observation["enabled"])
        with subprocess.Popen([demo, "attempt"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE) as child:
            try:
                child.stdin.write(json.dumps(plan).encode() + b"\n")
                child.stdin.flush()
                ready = barrier(child.stdout)
                launch = ready["launch"]
                expected = dict(ready=True, launch=launch, attempt=request["attempt"], media=request["media"],
                                expectedMS=42000, expectedSource="api")
                if encoded(ready) != encoded(expected) or str(UUID(launch)) != launch or launch in launches:
                    raise ValueError(f"{name}: unexpected or repeated launch barrier")
                launches.add(launch)
                if name == "valid":
                    captured = dict(journal, launch=launch)
                if name == "replayLaunch":
                    if captured is None:
                        raise ValueError("no accepted journal to replay")
                    observation = captured
                elif name not in ("missingLaunch", "wrongLaunch"):
                    observation = dict(observation, launch=launch)
                answer, error = child.communicate(json.dumps(observation).encode() + b"\n", timeout=15)
            finally:
                if child.poll() is None:
                    child.kill()
        if name in ("valid", "laterOnly"):
            expected = "met" if name == "valid" else "unknown"
            if child.returncode or answer.count(b"\n") != 1 or not answer.endswith(b"\n"):
                raise ValueError(f"{name}: synthetic projection failed: {error}")
            result = json.loads(answer, object_pairs_hook=unique_object)
            if result["outcome"] != expected or result["finding"] != expected or any(
                    result[key] != observation[key] for key in ("operation", "attempt", "session", "launch")):
                raise ValueError(f"{name}: expected {expected} for {operation}")
        else:
            reason = "invalidFlow" if name == "disabledWithFrame" else "scopeMismatch"
            if child.returncode != 1 or answer or error.strip() != f"OutcomeDemo: {reason}".encode():
                raise ValueError(f"{name}: expected {reason}: {error}")
    return [name for name in checks if name not in ("valid", "laterOnly")]
