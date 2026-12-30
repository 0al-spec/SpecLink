"""Project one local experiment onto a passport inventory and an ordered activation history."""

import hashlib
import json
import re


SCHEMA = "speclink.outcome_history.v1"
LIMIT = 128 * 1024


def check(ok, reason):
    if not ok:
        raise ValueError(reason)


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def encode(value):
    return (json.dumps(value, sort_keys=True, indent=2, allow_nan=False) + "\n").encode()


def identity(value):
    return digest(value.lower().encode("ascii"))


def document(*, passport, pointers, node, builds, history, focus, provenance):
    """The producer supplies checked facts. Never infer coverage from the observed subset."""
    metadata = passport["metadata"]
    ids = [item["id"] for item in passport["spec"]["intent"]["acceptance_criteria"]]
    check(0 < len(ids) <= 128 and len(ids) == len(set(ids)) and set(ids) == pointers.keys(),
          "incomplete passport inventory")
    check(len(set(pointers.values())) == len(ids) and
          all(re.fullmatch(r"/acceptance/(0|[1-9][0-9]{0,5})", p) for p in pointers.values()),
          "invalid criterion address")
    check(focus["criterion"] in ids, "missing focus")
    artifacts = {b["id"]: b["artifact_sha256"] for b in builds}
    check(2 <= len(builds) == len(artifacts) == len(set(artifacts.values())), "ambiguous build")
    seen = set()
    activations = []
    for sequence, activation in enumerate(history):
        build = activation["build"]
        check(activation["sequence"] == sequence and build in artifacts
              and activation["artifact_sha256"] == artifacts[build], "activation order or artifact")
        check(activation["id"] not in seen, "duplicate activation")
        seen.add(activation["id"])
        facts = activation["obligations"]
        check(set(facts) <= pointers.keys(), "unknown obligation")
        rows = []
        for criterion in ids:
            fact = facts.get(criterion, {"tests": 0, "attempts": []})
            selected = [a for a in fact["attempts"] if a["selected"]]
            check(len(selected) == int(criterion == focus["criterion"]), "ambiguous comparison")
            for item in selected:
                check(item["conditions_sha256"] == focus["conditions_sha256"], "different conditions")
            rows.append(dict(criterion=criterion, **fact))
        activations.append(dict(activation, obligations=rows))
    check({a["build"] for a in activations} == artifacts.keys(), "unactivated build")
    return dict(schema=SCHEMA, trust="provider_reported", admission="not_evaluated", scope="local",
                feature=metadata["feature_id"], passport_id=metadata["passport_id"], node=node,
                criteria=[dict(id=k, pointer=pointers[k]) for k in ids],
                builds=builds, activations=activations, focus=focus, provenance=provenance)
