"""Produce a private, independently pinnable SpecLink binding receipt for one build."""

import argparse
import json
import os
from pathlib import Path
import re

from bindings import role_bindings
from inputs import Client, blob, check, decode, digest, label
from observations import observations


def export(client, graph_bytes, artifact, repository, revision, profile, variant, cases, display=()):
    check(re.fullmatch(r"[A-Za-z0-9_-]{1,100}/[A-Za-z0-9_-][A-Za-z0-9_.-]{0,99}", repository)
          and re.fullmatch(r"[0-9a-f]{40}", revision), "operator revision")
    check(re.fullmatch(r"[0-9a-f]{64}", artifact), "artifact digest")
    graph = decode(graph_bytes)
    app = Client(client)
    names = ("passport.json", "plan.json", "mapping.json", "Catalog.json")
    passport, plan, mapping, catalog = (app.json(name) for name in names)
    roles, rule, fixture = role_bindings(app, graph, passport, plan, mapping, catalog)
    for name in names + ("source-lock.json",):
        check(app.pin(name) == app.pin("operations/inputs/" + name), "staged inputs")
    check(app.pin("Catalog.json") == app.pin("operations/Catalog.json"), "staged catalog")
    records = observations(app, catalog, mapping, "sha256:" + artifact, cases, display)
    pins = {name: app.pin(name)[7:] for name in names + ("source-lock.json", "operations/bound/snapshot.json")}
    return dict(schema="speclink.symbol_bindings.v1", repository=repository, revision=revision,
                revision_source="operator_manifest", variant=label(variant), profile=label(profile),
                graph_sha256=digest(graph_bytes), artifact_sha256=artifact, fixture_revision=fixture,
                module=graph["module"]["name"], graph_tool=graph["metadata"]["generator"],
                passport_id=catalog["passport"]["id"],
                feature_id=catalog["passport"]["feature"], binding=plan["binding_id"],
                criterion=rule["id"], criterion_text=rule["text"],
                pins=pins, roles=roles, observations=records, trust="provider_reported", admission="not_evaluated")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("client", "graph", "binary", "output"):
        parser.add_argument("--" + name, type=Path, required=True)
    for name in ("repository", "revision", "profile", "variant"):
        parser.add_argument("--" + name, required=True)
    parser.add_argument("--case", action="append", default=[], help="Local operation directory name")
    parser.add_argument("--display-code", action="append", default=[], metavar="SLOT=VALUE",
                        help="Allow this exact unassessed decision or output code in the private receipt")
    args = parser.parse_args()
    try:
        result = export(args.client, blob(args.graph, 16 * 1024**2), digest(blob(args.binary, 128 * 1024**2)),
                        args.repository, args.revision, args.profile, args.variant, args.case, args.display_code)
        data = (json.dumps(result, indent=2, sort_keys=True, allow_nan=False) + "\n").encode()
        check(len(data) <= 128 * 1024, "receipt size")
        check(args.output.parent.resolve(strict=True) == args.output.parent.absolute(), "output directory")
        with os.fdopen(os.open(args.output, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as file:
            file.write(data)
        print(digest(data))
    except (OSError, KeyError, ValueError, TypeError, AttributeError, RecursionError, OverflowError,
            IndexError, RuntimeError):
        parser.error("Invalid or inconsistent symbol binding inputs, or unavailable output")


if __name__ == "__main__":
    main()
