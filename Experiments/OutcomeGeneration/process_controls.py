"""Synthetic process controls. They never enter the PlayerResume archive."""
import hashlib
import json
from pathlib import Path
import subprocess
from uuid import uuid4


def reject_stale(demo, generator, area, verify_catalog, pins):
    # The generator accepts a fresh owner name. A client built with the old catalog must refuse it.
    here = Path(__file__).resolve().parent
    rows = json.loads((here / "bindings.json").read_bytes())
    gate, = (row for row in rows if row["profile"] == "gate")
    gate["owner"] = "Alternate" + gate["owner"]
    config = area / "renamed.json"
    config.write_text(json.dumps(rows, indent=2) + "\n")
    output = area / "Renamed.swift"
    subprocess.run([generator, config, here.parent / "TicketGate/passport.json",
                    here.parent / "PlayerResume/passport.json", output], check=True, timeout=15)
    if not output.is_file() or not output.stat().st_size:
        raise ValueError("expected successful generation for renamed owner")
    try:
        verify_catalog(demo, hashlib.sha256(config.read_bytes()).hexdigest(), pins)
    except ValueError as error:
        if "stale OutcomeDemo catalog" in str(error):
            return
        raise
    raise ValueError("accepted a demo built for a different owner")


def check(demo):
    def uid():
        return str(uuid4())

    request = dict(run=uid(), activation=uid(), build="A", enabled=True, attempt=uid(),
                   media="clip-a", apiMS=42000, mode="normal", prior=None)
    operation, call = uid(), uid()
    samples = []
    for point, code in (("decision", 42000), ("input", 42000), ("output", 1)):
        event = dict(operation=operation, call=call, event=uid(), point=point, code=code)
        if samples:
            event["after"] = samples[-1]["event"]
        samples.append(event)
    frame = dict(operation=operation, slot="first", media="clip-a", positionMS=42000, presentedTime=1.0)
    later = dict(frame, slot="later", presentedTime=2.0)
    journal = dict(request, operation=operation, session=uid(), source="api", calls=1, entryMS=42000,
                   handoff="linked", samples=samples, frame=frame, later=later)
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
    }
    for name, observation in checks.items():
        plan = dict(request, enabled=observation["enabled"])
        payload = json.dumps(plan) + "\n" + json.dumps(observation) + "\n"
        result = subprocess.run([demo, "attempt"], input=payload, capture_output=True, text=True, timeout=15)
        lines = result.stdout.splitlines()
        if not lines or json.loads(lines[0]).get("ready") is not True:
            raise ValueError(f"{name}: missing barrier: {result.stderr}")
        if name in ("valid", "laterOnly"):
            expected = "met" if name == "valid" else "unknown"
            if result.returncode or len(lines) != 2:
                raise ValueError(f"{name}: synthetic projection failed: {result.stderr}")
            answer = json.loads(lines[1])
            if answer["outcome"] != expected or answer["finding"] != expected:
                raise ValueError(f"{name}: expected {expected}")
        else:
            reason = "invalidFlow" if name == "disabledWithFrame" else "scopeMismatch"
            if result.returncode != 1 or len(lines) != 1 or reason not in result.stderr:
                raise ValueError(f"{name}: expected {reason}: {result.stderr}")
    return [name for name in checks if name not in ("valid", "laterOnly")]
