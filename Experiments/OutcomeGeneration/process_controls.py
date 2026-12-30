"""Synthetic process controls. They never enter the PlayerResume archive."""
import hashlib
import json
from pathlib import Path
import subprocess
from uuid import UUID, uuid4

from pilot import encoded, unique_object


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
