"""Resolve plan slots and an optional binding owner to Swift declarations."""

import json
import re

from inputs import check, digest, label, one, version


SLOTS = ("decision", "consumer", "output")


def source_scope(client, module, mapping, catalog):
    lock = client.json("source-lock.json")
    files = lock["files"]
    check(type(files) is dict and {"Package.swift", "binding.json"} <= files.keys()
          and len(files) <= 512, "source inventory")
    revision = digest(json.dumps(files, sort_keys=True).encode())[:40]
    check(lock["revision"] == revision == mapping["client"]["revision"], "fixture revision")
    for path, expected in files.items():
        check(client.pin(path) == expected, "source lock")
    check(client.json("binding.json") == mapping["client"]["bind"], "binding lock")

    snapshot = client.json("operations/bound/snapshot.json")
    check(version(snapshot["schemaVersion"], 1)
          and snapshot["catalogDigest"] == client.pin("Catalog.json")
          and snapshot["packageDigest"] == client.pin("package.json"), "stale snapshot")
    package = client.json("package.json")
    target = one((t for t in package["targets"] if t["name"] == module), "target")
    check(target["c99name"] == module and target["module_type"] == "SwiftTarget", "target type")
    sources = {target["path"] + "/" + name for name in target["sources"]}
    check(0 < len(snapshot["sources"]) <= 512 and sources <= snapshot["sources"].keys()
          and all(path.endswith(".generated.swift") or path in files for path in sources), "target sources")
    for path, expected in snapshot["sources"].items():
        check(client.pin(path) == expected, "changed snapshot source")
    check(catalog["mode"] == "passport_local" and catalog["namespace"] == mapping["namespace"]
          and version(catalog["version"], 4, 7),
          "catalog mode")
    return revision, sources & files.keys(), snapshot["links"]


def declaration(client, graph, anchor, method):
    # The supported Swift profile has unary, unlabelled functions and a single owner method.
    parts = anchor["symbol"].split(".")
    check(len(parts) == (2 if method else 1), "declaration shape")
    name = parts[-1]
    parts[-1] += "(_:)"
    node = one((s for s in graph["symbols"] if s["pathComponents"] == parts), "ambiguous declaration")
    uid = node["identifier"]["precise"]
    kind = "swift.method" if method else "swift.func"
    check(node["kind"]["identifier"] == kind and node["identifier"]["interfaceLanguage"] == "swift"
          and re.fullmatch(r"s:\S{1,2046}", uid), "unsupported symbol")
    if method:
        owner = one((s for s in graph["symbols"] if s["pathComponents"] == parts[:1]), "owner")
        parent = one((r for r in graph["relationships"] if r["kind"] == "memberOf"
                      and r["source"] == uid), "member edge")
        check(parent["target"] == owner["identifier"]["precise"], "different owner")
    source = anchor["path"]
    loc = node["location"]
    check(loc["uri"] == client.path(source).as_uri(), "foreign graph location")
    line, column = loc["position"]["line"], loc["position"]["character"]
    lines = client.read(source).splitlines()
    check(type(line) is int and type(column) is int and 0 <= line < len(lines) and column >= 5
          and lines[line][column - 5:].startswith(("func " + name + "(").encode()), "source location")
    return dict(precise=uid, kind=kind, symbol=".".join(parts), path=source, line=line + 1, column=column + 1)


def role_bindings(client, graph, passport, plan, mapping, catalog):
    module = label(graph["module"]["name"])
    ids = [n["identifier"]["precise"] for n in graph["symbols"]]
    check(0 < len(ids) <= 20000 and len(ids) == len(set(ids)), "duplicate ID")
    revision, sources, links = source_scope(client, module, mapping, catalog)
    m, c = mapping["client"], catalog["client"]
    meta, spec = passport["metadata"], passport["spec"]
    identity = dict(id=label(meta["passport_id"]), feature=label(meta["feature_id"]),
                    version=meta["version"], digest=client.pin("passport.json"))
    check(passport["artifact_kind"] == "feature_passport" and version(passport["schema_version"], 1)
          and type(meta["version"]) is str and identity == catalog["passport"]
          and plan["passport_digest"] == identity["digest"],
          "passport")
    check(version(plan["schema_version"], 1) and plan["scope"] == "observed_use" and plan.get("inputs") == []
          and type(plan["profile"]) is str and plan["profile"].strip()
          and plan["profile"] == c["profile"] == m["profile"]
          and c["planDigest"] == m["planDigest"] == client.pin("plan.json")
          and c["mappingDigest"] == client.pin("mapping.json"), "plan or mapping")
    criterion = label(plan["criterion_id"])
    rule = one((r for r in spec["intent"]["acceptance_criteria"] if r["id"] == criterion), "criterion")
    impl = spec["implementation"]
    binding = one((b for b in impl["bindings"] if b["id"] == plan["binding_id"]), "binding")
    check(binding.get("contract_ref_ids") in (None, [])
          and criterion in binding["acceptance_criteria_ids"] and mapping["criterion"] == criterion
          and label(binding["id"]) == m["binding"], "binding scope")
    repository = one(impl["repositories"], "passport repository")["name"]
    owner = m["bind"].get("owner")
    check(("owner" in c) == ("owner" in m["bind"]) == (owner is not None)
          == any(link["kind"] == "binding" for link in links)
          and (owner is None or type(owner) is dict and owner and catalog["version"] == 7),
          "owner declaration")
    reserved = {"trace_sequence", m["inputLink"], m["outputLink"]}
    check(len(reserved) == 3 and all(type(key) is str and key.strip() for key in reserved)
          and all(type(m[slot]["field"]) is str and m[slot]["field"]
                  and m[slot]["field"] not in reserved for slot in SLOTS), "link fields")
    roles = {}
    for slot in SLOTS + (("binding",) if owner else ()):
        method = slot == "binding"
        entry = c["owner" if method else slot]
        eid = label(owner["element"] if method else plan[slot]["element_id"])
        element = one((e for e in impl["elements"] if e["id"] == eid), "element")
        anchor = one(element["anchors"], "anchor")
        check(entry["element"] == eid and anchor == entry["anchor"] and anchor["revision"] == revision
              and anchor["module"] == module and anchor["language"] == "swift"
              and anchor["repository"] == repository and anchor["path"] in sources, "anchor scope")
        if method:
            check(entry == dict(owner, anchor=anchor, port=m["bind"]["port"], inputMember=m["bind"]["inputMember"])
                  and element["role"] == "binding", "owner")
        else:
            probe = one((p for p in spec["evidence"]["probes"] if p["id"] == plan[slot]["probe_id"]), "probe")
            runtime = probe.get("required_runtime_fields")
            check(type(runtime) is list and {"operation_id", "invocation_id"} <= set(runtime), "runtime fields")
            fields = {"trace_sequence", entry["field"]}
            if slot != "decision":
                parent, link = ("decision", "inputLink") if slot == "consumer" else ("consumer", "outputLink")
                fields.add(m[link])
                uses = element.get("uses")
                check(type(uses) is list and [u["element_id"] for u in uses if u["relation"] == "consumes"]
                      == [plan[parent]["element_id"]], "consumes link")
            check(element["role"] != "test" and probe["required"] is True
                  and probe["event"] == "fp.feature.code_path.executed"
                  and probe["id"] == entry["probe"] and probe["element_ids"] == [eid]
                  and type(probe["attributes"]) is list and fields <= set(probe["attributes"])
                  and m[slot] == dict(element=eid, field=entry["field"]),
                  "plan slot")
        row = declaration(client, graph, anchor, method)
        if method or slot == "decision":
            site = entry if method else one(catalog["sites"], "site")
            if not method:
                check(mapping["site"] == {"name": site["name"], "code": site["code"]}
                      and site["anchor"] == anchor and site["criteria"] == [criterion]
                      and site["element"] == mapping["element"] == eid and site["binding"] == binding["id"]
                      and site["probe"] == entry["probe"], "decision site")
            kind = "binding" if method else "implements"
            link = one((l for l in links if l["kind"] == kind), "snapshot link")
            check(link["reference"] == catalog["namespace"] + "." + site["name"]
                  and link["code"] == site["code"] and link["symbol"] == anchor["symbol"]
                  and link["path"] == row["path"] and link["line"] == row["line"]
                  and link["column"] == row["column"] - 5, "snapshot declaration")
        roles[slot] = dict(row, element=eid, passportRole=label(element["role"]))
    check(len(set(binding["element_ids"])) == len(binding["element_ids"]) == len(roles)
          and set(binding["element_ids"]) == {row["element"] for row in roles.values()}
          and len({r["precise"] for r in roles.values()}) == len(roles), "binding coverage")
    return roles, rule, revision
