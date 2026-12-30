"""Mutate detached copies of this invocation's receipts. Keep all positive evidence intact."""

import json
import shutil

from Examples.BoundDispatch.trial import digest, read, require

from .oracle import Matrix, projection


def rejects_swaps(work, app, producer):
    area = work / "oracle-controls"
    area.mkdir()
    catalog, mapping = projection(app)
    ops = app / "operations"
    shutil.copytree(ops / "inputs", area / "inputs")
    shutil.copy(ops / "Catalog.json", area)
    case = area / "correct"
    shutil.copytree(ops / "correct", case)
    checks = []

    def guard(reason, binary=producer):
        try:
            Matrix(work, set()).operation(case, catalog, mapping, digest(binary))
        except ValueError as error:
            require(reason in str(error), f"Unexpected rejection: {error}")
            checks.append(reason)
            return
        raise ValueError("Accepted " + reason)

    guard("Foreign request", app / "Package.swift")
    report = case / "use.json"
    original = report.read_bytes()
    shutil.copyfile(ops / "masked/use.json", report)
    guard("Detached review")
    report.write_bytes(original)
    event = case / "events/event-2.json"
    foreign = read(ops / "masked/events/event-1.json")
    changed = read(event)
    changed["observation"]["attributes"][mapping["inputLink"]] = foreign["integrity"]["event_id"]
    event.write_text(json.dumps(changed))
    guard("Wrong parent")

    ids = Matrix(work, set())
    token = read(case / "request.json")["operationID"]
    ids.claim(token)
    try:
        ids.claim(token.lower())
    except ValueError as error:
        require("Reused identity" in str(error), str(error))
        checks.append("Reused identity")
    require(len(checks) == 4, "Missed replay guard")
    print("Rejected detached evidence:", ", ".join(checks), flush=True)
