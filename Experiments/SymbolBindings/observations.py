"""Cross-check a local observed_use journal. Export only short codes and digests."""

import json
import re
from uuid import UUID

from bindings import SLOTS
from inputs import check, digest, one, version


def token(value):
    check(type(value) is str and re.fullmatch(r"[a-zA-Z0-9_.-]{1,96}", value), "non-code value")
    return value


def event(client, path, slot, request, catalog, sequence):
    raw = client.json(path)
    role, identity = catalog["client"][slot], catalog["passport"]
    fp, run, delivery = raw["feature_passport"], raw["runtime"], raw["delivery"]
    check(raw["artifact_kind"] == "feature_observation" and version(raw["schema_version"], 1)
          and raw["event_name"] == "fp.feature.code_path.executed"
          and fp == dict(passport_id=identity["id"], feature_id=identity["feature"],
                         version=identity["version"], digest=identity["digest"], probe_id=role["probe"])
          and raw["implementation_element_id"] == role["element"]
          and delivery == dict(request["delivery"], git_sha=request["revision"],
                               artifact_digest=request["artifactDigest"])
          and run["operation_id"] == request["operationID"], "event context")
    attrs = raw["observation"]["attributes"]
    check(raw["observation"]["result"] == "success" and attrs["trace_sequence"] == str(sequence),
          "event order")
    row = dict(sequence=sequence, digest=client.pin(path), element=role["element"], probe=role["probe"],
               eventID=token(raw["integrity"]["event_id"]), invocationID=token(run["invocation_id"]))
    return row, attrs


def owner_entry(client, root, operation, tokens):
    """The instrumented owner has its own journal, independent of the handoff."""
    link = one((row for row in client.json("operations/bound/snapshot.json")["links"]
                if row["kind"] == "binding"), "owner link")
    prefix = UUID(operation).int >> 64
    entries = client.json(root + "entries.json")
    check(prefix not in tokens and entries["operation"] == prefix, "operation prefix")
    tokens.add(prefix)
    hit = one(entries["hits"], "owner entry")
    source = hit["source"]
    check(hit["operation"] == prefix and hit["digest"] == client.pin("Catalog.json")
          and hit["code"] == link["code"] and source["path"] == str(client.path(link["path"]))
          and all(source[k] == link[k] for k in ("symbol", "line", "column")), "owner source")


def observed(client, root, request, catalog, mapping, paths):
    report = client.json(root + "use.json")
    context = report["context"]
    check(version(report["schemaVersion"], 1) and report["mode"] == "provider_reported"
          and report["admission"] == "not_evaluated" and context["scope"] == "observed_use"
          and context["passport"] == catalog["passport"] and context["profile"] == mapping["profile"]
          and context["sources"] == [dict(element=mapping[s]["element"], language="swift",
                                          resolution="not_requested") for s in SLOTS]
          and context["planDigest"] == request["usePlanDigest"]
          and context["requestDigest"] == client.pin(root + "request.json")
          and all(context[k] == request[k] for k in ("revision", "operationID", "binding", "criterion",
                                                     "artifactDigest", "delivery")), "report context")
    ids, calls, values = {}, set(), {}
    for entry in report["events"]:
        i = entry["sequence"]
        check(type(i) is int and 1 <= i <= 3 and i not in ids, "event index")
        slot = SLOTS[i - 1]
        row, attrs = event(client, root + f"events/event-{i}.json", slot, request, catalog, i)
        check(entry == row and row["eventID"] not in ids.values(), "event reference")
        call, _, suffix = row["invocationID"].rpartition("-")
        check(call and suffix == str(i), "invocation")
        calls.add(call)
        ids[i] = row["eventID"]
        values[slot] = token(attrs[mapping[slot]["field"]])
        if i > 1:
            parent = token(attrs[mapping["inputLink" if i == 2 else "outputLink"]])
            check(parent == ids[i - 1] if i - 1 in ids else parent not in ids.values(), "event chain")
    check(len(calls) <= 1 and paths == {f"event-{i}.json" for i in ids}
          and list(ids) in ([], [1], [1, 2], [1, 3], [1, 2, 3]), "event coverage")
    # A gap breaks the chain even when a later output event exists.
    findings, verdicts = {}, {}
    for field, verdict in (("matches", "match"), ("findings", "mismatch")):
        for item in report[field]:
            i = item["sequence"]
            check(type(i) is int and 1 <= i <= 3 and i not in findings, "duplicate boundary")
            slot = SLOTS[i - 1]
            check(item["boundary"] == ("consumer_input" if i == 2 else slot), "boundary")
            if i not in ids:
                check(field == "findings" and item["reason"] == "missing_event", "missing evidence")
            else:
                check(item["field"] == mapping[slot]["field"]
                      and (field == "matches" or item["reason"] == "mismatch")
                      and item["value" if field == "matches" else "observed"] == values[slot],
                      "observation mismatch")
                # The first two boundaries carry the decision code unchanged.
                # Only the provider's profile knows how to interpret the output.
                if slot != "output":
                    expected = token(request["expected"][slot])
                    check((field == "matches") == (values[slot] == expected)
                          and item.get("expected", expected) == expected, "incorrect code verdict")
                verdicts[slot] = verdict
            findings[i] = item
    prefix = next((i - 1 for i in (1, 2, 3) if i not in ids), 3)
    check(set(range(1, 4)) - ids.keys() <= findings.keys()
          and set(verdicts) == set(SLOTS[:prefix]), "missing or unlinked verdict")
    status = "consistent" if prefix == 3 else "missing_evidence"
    check(report["status"] == ("inconsistent" if "mismatch" in verdicts.values() else status),
          "report summary")
    if prefix < 2:
        return values, list(ids.values()), "unavailable", verdicts
    # Compare delivery with the actual selection. A wrong choice can still reach the consumer.
    return values, list(ids.values()), "received" if values["consumer"] == values["decision"] else "changed", verdicts


def observations(client, catalog, mapping, artifact, names, display):
    check(len(names) <= 32 and len(set(names)) == len(names), "operation selection")
    for item in display:
        slot, _, value = item.partition("=")
        check(slot in ("decision", "output") and token(value), "display code")
    operations, seen, tokens, rows = set(), set(), set(), []
    for name in sorted(names):
        root = "operations/" + token(name) + "/"
        request = client.json(root + "request.json")
        op = token(request["operationID"])
        check(op not in operations and request["artifactDigest"] == artifact
              and request["revision"] == mapping["client"]["revision"]
              and request["binding"] == mapping["client"]["binding"]
              and request["criterion"] == mapping["criterion"]
              and request["usePlanDigest"] == catalog["client"]["planDigest"], "different operation or build")
        operations.add(op)
        owner = "owner" in catalog["client"]
        if owner:
            owner_entry(client, root, op, tokens)
        folder = client.path(root + "events")
        check(folder.resolve(strict=True) == folder and folder.is_dir(), "events directory")
        paths = {p.name for p in folder.iterdir()}
        if client.path(root + "refusal.json").exists():
            check(not client.path(root + "use.json").exists() and paths == {"event-1.json"}, "refusal events")
            row, attrs = event(client, root + "events/event-1.json", "decision", request, catalog, 1)
            refusal = client.json(root + "refusal.json")
            check(refusal["outcome"] == "refused" and refusal["decisionDigest"] == row["digest"]
                  and refusal["failure"] == request["expected"]["failure"]
                  and refusal["effects"]["label"] == request["expected"]["unchanged"]
                  and refusal["effects"] == client.json(root + "effects.json")
                  and refusal["effects"]["renders"] == refusal["effects"]["writes"] == 0, "refusal receipt")
            values = {"decision": token(attrs[mapping["client"]["decision"]["field"]])}
            ids, delivery, verdicts = [row["eventID"]], "refused", {}
        else:
            values, ids, delivery, verdicts = observed(client, root, request, catalog, mapping["client"], paths)
        check(not seen.intersection(ids), "event reuse")
        seen.update(ids)
        # Outside the linked prefix the provider has not authorized any
        # display value. Preserve event presence even when withholding the code.
        for slot in values.keys() - verdicts.keys():
            if slot + "=" + values[slot] not in display:
                values[slot] = None
        pins = {k[len(root):]: v for k, v in client.pins.items() if k.startswith(root)}
        rows.append(dict(case=name, operation=digest(op.encode()), delivery=delivery, values=values,
                         owner_entry=owner,
                         verdicts=verdicts, evidence=digest(json.dumps(pins, sort_keys=True).encode())))
    return rows
