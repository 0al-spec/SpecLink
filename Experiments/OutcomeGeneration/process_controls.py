"""Synthetic process controls. They never enter the PlayerResume archive."""
import json
import subprocess
from uuid import uuid4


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
    }
    for name, observation in checks.items():
        payload = json.dumps(request) + "\n" + json.dumps(observation) + "\n"
        result = subprocess.run([demo, "attempt"], input=payload, capture_output=True, text=True, timeout=15)
        lines = result.stdout.splitlines()
        if not lines or json.loads(lines[0]).get("ready") is not True:
            raise ValueError(f"{name}: missing barrier: {result.stderr}")
        if name == "valid":
            if result.returncode or len(lines) != 2 or json.loads(lines[1])["outcome"] != "met":
                raise ValueError(f"{name}: synthetic projection failed: {result.stderr}")
        elif result.returncode == 0 or len(lines) != 1 or "scopeMismatch" not in result.stderr:
            raise ValueError(f"{name}: expected a scope rejection: {result.stderr}")
    return list(checks)[1:]
