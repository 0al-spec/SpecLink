"""Synthetic observed_use client. No Swift compiler or stored project data required."""

from copy import deepcopy
import json
from pathlib import Path
import shutil
import tempfile
import unittest

from export import export
from inputs import decode, digest


def data(value):
    return json.dumps(value, sort_keys=True).encode()


def pin(raw):
    return "sha256:" + digest(raw)


class ExportTests(unittest.TestCase):
    def write(self, name, value):
        file = self.root / name
        file.parent.mkdir(parents=True, exist_ok=True)
        raw = value if isinstance(value, bytes) else data(value)
        file.write_bytes(raw)
        return pin(raw)

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.configure(owner=False)

    def configure(self, owner):
        self.scope = dict(repository="example/app", revision="a" * 40, profile="debug",
                          variant="standard", artifact="f" * 64, cases=[])
        self.path = "Sources/Client/Gate.swift"
        self.slots = ("decision", "consumer", "output")
        self.names = ("decide", "drive", "read")
        self.fields = ("choice", "input", "motion")
        self.graph = dict(module={"name": "Client"}, metadata={"generator": "test"}, symbols=[])
        code = "".join(f"func {name}(_ t: Ticket) -> Ticket {{ t }}\n" for name in self.names)
        bind = {}
        if owner:
            bind = dict(inputMember="ticket", port={"name": "gate"},
                        owner=dict(name="prepare", element="setup", code=23))
            code += "struct Gate {\n    func callAsFunction(_ t: Ticket) -> Ticket { t }\n}\n"
        self.files = {self.path: self.write(self.path, code.encode()),
                      "Package.swift": self.write("Package.swift", b"// fixture"),
                      "binding.json": self.write("binding.json", bind)}
        self.rev = digest(data(self.files))[:40]
        self.write("source-lock.json", dict(files=self.files, revision=self.rev))
        self.plan = dict(schema_version=1, profile="gate", scope="observed_use", inputs=[],
                         binding_id="gate", criterion_id="closed")
        self.mapping = dict(client=dict(profile="gate", revision=self.rev, bind=bind, binding="gate",
                                        inputLink="fromDecision", outputLink="fromConsumer"),
                            criterion="closed", namespace="GateSpec", element="decide", site=dict(name="check", code=1))
        self.cat = dict(client=dict(profile="gate"), namespace="GateSpec", version=4, mode="passport_local")
        elements, probes = [], []
        for i, (slot, name, field) in enumerate(zip(self.slots, self.names, self.fields)):
            anchor = dict(repository="Example", revision=self.rev, language="swift", module="Client",
                          path=self.path, symbol=name)
            elements.append(dict(id=name, role=("policy", "actuator", "sensor")[i], anchors=[anchor]))
            if i:
                elements[-1]["uses"] = [dict(relation="consumes", element_id=self.names[i - 1])]
            fields = ["trace_sequence", field] + (["fromDecision" if i == 1 else "fromConsumer"] if i else [])
            probes.append(dict(id=name, element_ids=[name], attributes=fields,
                               required_runtime_fields=["operation_id", "invocation_id"],
                               required=True, event="fp.feature.code_path.executed"))
            self.plan[slot] = dict(element_id=name, probe_id=name)
            self.mapping["client"][slot] = dict(element=name, field=field)
            self.cat["client"][slot] = dict(element=name, field=field, probe=name, anchor=anchor)
            self.graph["symbols"].append(dict(identifier=dict(precise="s:" + name, interfaceLanguage="swift"),
                kind={"identifier": "swift.func"}, pathComponents=[name + "(_:)"],
                location=dict(uri=(self.root / self.path).as_uri(), position=dict(line=i, character=5))))
        binding = dict(id="gate", acceptance_criteria_ids=["closed"], element_ids=list(self.names))
        self.passport = dict(artifact_kind="feature_passport", schema_version=1,
            metadata=dict(passport_id="pass", feature_id="gate", version="1"),
            spec=dict(implementation=dict(elements=elements, bindings=[binding], repositories=[dict(name="Example")]),
                      evidence=dict(probes=probes), intent=dict(acceptance_criteria=[dict(id="closed", text="Deny.")])))
        self.cat["sites"] = [dict(name="check", code=1, criteria=["closed"], binding="gate", element="decide",
                                  anchor=elements[0]["anchors"][0], probe="decide")]
        package = dict(targets=[dict(name="Client", c99name="Client", module_type="SwiftTarget",
                                     path="Sources/Client", sources=["Gate.swift"])])
        self.snapshot = dict(schemaVersion=1, packageDigest=self.write("package.json", package),
                             sources=self.files.copy(), links=[dict(kind="implements", path=self.path,
                                 symbol="decide", reference="GateSpec.check", code=1, line=1, column=1)])
        if owner:
            anchor = dict(elements[0]["anchors"][0], symbol="Gate.callAsFunction")
            elements.append(dict(id="setup", role="binding", anchors=[anchor]))
            binding["element_ids"].append("setup")
            self.cat["version"] = 7
            self.cat["client"]["owner"] = dict(bind["owner"], anchor=anchor, port=bind["port"], inputMember="ticket")
            self.snapshot["links"].append(dict(kind="binding", path=self.path, symbol=anchor["symbol"],
                                               reference="GateSpec.prepare", code=23, line=5, column=5))
            self.graph["symbols"].extend([
                dict(identifier={"precise": "s:Gate"}, pathComponents=["Gate"]),
                dict(identifier=dict(precise="s:setup", interfaceLanguage="swift"), kind={"identifier": "swift.method"},
                     pathComponents=["Gate", "callAsFunction(_:)"],
                     location=dict(uri=(self.root / self.path).as_uri(), position=dict(line=4, character=9)))])
            self.graph["relationships"] = [dict(kind="memberOf", source="s:setup", target="s:Gate")]
        self.seal()

    def seal(self):
        self.plan["passport_digest"] = self.write("passport.json", self.passport)
        self.cat["passport"] = dict(id="pass", feature="gate", version="1", digest=self.plan["passport_digest"])
        self.mapping["client"]["planDigest"] = self.cat["client"]["planDigest"] = self.write("plan.json", self.plan)
        self.cat["client"]["mappingDigest"] = self.write("mapping.json", self.mapping)
        self.snapshot["catalogDigest"] = self.write("Catalog.json", self.cat)
        self.write("operations/bound/snapshot.json", self.snapshot)
        for name in ("plan.json", "mapping.json", "passport.json", "Catalog.json", "source-lock.json"):
            self.write("operations/inputs/" + name, (self.root / name).read_bytes())
        self.write("operations/Catalog.json", self.cat)

    def run_export(self):
        return export(self.root, data(self.graph), **self.scope)

    def test_separate_passport_and_plan_roles(self):
        receipt = self.run_export()
        self.assertEqual(receipt["roles"]["decision"]["passportRole"], "policy")
        self.assertEqual(receipt["roles"]["consumer"]["precise"], "s:drive")
        self.assertEqual(receipt["observations"], [])
        self.assertNotIn(str(self.root), json.dumps(receipt))
        self.assertNotEqual(receipt["revision"], receipt["fixture_revision"])

    def test_swapped_plan_roles_fail_even_with_new_digests(self):
        self.plan["decision"], self.plan["consumer"] = self.plan["consumer"], self.plan["decision"]
        self.seal()
        with self.assertRaises(ValueError):
            self.run_export()

    def reject_resealed(self, reason):
        self.seal()
        self.journal(["deny", "deny", "closed"])
        with self.assertRaisesRegex(ValueError, reason):
            self.run_export()

    def test_only_consumes_links_determine_the_handoff(self):
        elements = self.passport["spec"]["implementation"]["elements"]
        elements[1]["uses"].append(dict(relation="evaluates", element_id="read"))
        self.seal()
        self.journal(["deny", "deny", "closed"])
        self.assertEqual(self.run_export()["observations"][0]["delivery"], "received")
        for index, wrong_parent in ((1, "read"), (2, "decide")):
            child = elements[index]
            valid = child.pop("uses")
            with self.subTest(slot=self.slots[index], uses="absent"):
                self.reject_resealed("consumes link")
            for uses in ([], valid * 2, [dict(relation="consumes", element_id=wrong_parent)],
                         [dict(relation="evaluates", element_id=self.names[index - 1])]):
                with self.subTest(slot=self.slots[index], uses=uses):
                    child["uses"] = uses
                    self.reject_resealed("consumes link")
            child["uses"] = valid

    def test_every_probe_requires_both_runtime_ids(self):
        for probe in self.passport["spec"]["evidence"]["probes"]:
            fields = probe["required_runtime_fields"]
            for field in fields:
                with self.subTest(probe=probe["id"], missing=field):
                    probe["required_runtime_fields"] = [key for key in fields if key != field]
                    self.reject_resealed("runtime fields")
            probe["required_runtime_fields"] = fields

    def test_local_plan_requires_explicit_empty_inputs_and_no_contract(self):
        binding = self.passport["spec"]["implementation"]["bindings"][0]
        binding["contract_ref_ids"] = []
        self.seal()
        self.run_export()
        binding["contract_ref_ids"] = ["external"]
        self.reject_resealed("binding scope")
        del binding["contract_ref_ids"]
        del self.plan["inputs"]
        self.reject_resealed("plan or mapping")
        for invalid in (None, False, 0, "", {}, [self.plan["decision"]]):
            with self.subTest(inputs=invalid):
                self.plan["inputs"] = invalid
                self.reject_resealed("plan or mapping")

    def test_strict_schema_versions(self):
        for document, key, reason in ((self.plan, "schema_version", "plan or mapping"),
                                      (self.passport, "schema_version", "passport"),
                                      (self.snapshot, "schemaVersion", "stale snapshot"),
                                      (self.cat, "version", "catalog mode")):
            original = document[key]
            for invalid in (True, float(original)):
                with self.subTest(reason=reason, invalid=invalid):
                    document[key] = invalid
                    self.reject_resealed(reason)
            document[key] = original

    def test_link_attributes_must_be_distinct_from_value_fields(self):
        self.mapping["client"]["inputLink"] = "input"
        self.reject_resealed("link fields")

    def test_stale_probe_and_ambiguous_anchors(self):
        p = self.passport["spec"]
        p["evidence"]["probes"][0]["element_ids"] = ["drive"]
        self.seal()
        with self.assertRaises(ValueError):
            self.run_export()
        p["evidence"]["probes"][0]["element_ids"] = ["decide"]
        p["implementation"]["elements"][0]["anchors"] *= 2
        self.seal()
        with self.assertRaises(ValueError):
            self.run_export()

    def test_symbol_from_same_relative_path_in_another_checkout_is_not_evidence(self):
        self.graph["symbols"][1]["location"]["uri"] = "file:///other/" + self.path
        with self.assertRaises(ValueError):
            self.run_export()

    def test_overload_and_duplicate_id(self):
        extra = deepcopy(self.graph["symbols"][0])
        self.graph["symbols"].append(extra)
        with self.assertRaises(ValueError):
            self.run_export()
        extra["identifier"]["precise"] += "Overload"
        with self.assertRaises(ValueError):
            self.run_export()

    def test_reject_changed_source_dangling_owner_and_duplicate_keys(self):
        self.mapping["client"]["bind"]["owner"] = {"element": "prepare"}
        self.seal()
        with self.assertRaises(ValueError):
            self.run_export()
        self.mapping["client"]["bind"] = {}
        self.seal()
        self.write(self.path, b"// changed")
        with self.assertRaises(ValueError):
            self.run_export()
        with self.assertRaises(ValueError):
            decode(b'{"role": 0, "role": 1}')

    def journal(self, values, *, wrong_parent=False, gap=False):
        self.scope["cases"] = ["example"]
        root = "operations/example/"
        request = dict(artifactDigest="sha256:" + self.scope["artifact"], revision=self.rev,
                       expected=dict(decision="deny", consumer="deny", output="closed"),
                       operationID="00000000-0000-0007-bbbb-000000000002", delivery={"environment": "local"}, binding="gate",
                       criterion="closed", usePlanDigest=self.cat["client"]["planDigest"])
        context = dict(request, passport=self.cat["passport"], scope="observed_use", profile="gate",
                       sources=[dict(element=name, language="swift", resolution="not_requested") for name in self.names],
                       planDigest=request["usePlanDigest"], requestDigest=self.write(root + "request.json", request))
        report = dict(schemaVersion=1, mode="provider_reported", admission="not_evaluated", context=context,
                      events=[], matches=[], findings=[], status="missing_evidence" if gap else "consistent")
        for i, (value, slot, name, field) in enumerate(zip(values, self.slots, self.names, self.fields), 1):
            boundary = "consumer_input" if i == 2 else slot
            if gap and i == 2:
                report["findings"].append(dict(boundary=boundary, sequence=i, reason="missing_event"))
                continue
            attrs = dict(trace_sequence=str(i))
            attrs[field] = value
            if i > 1:
                attrs["fromDecision" if i == 2 else "fromConsumer"] = "other" if wrong_parent else str(i - 1)
            raw = dict(artifact_kind="feature_observation", schema_version=1, event_name="fp.feature.code_path.executed",
                       implementation_element_id=name, delivery=dict(environment="local", git_sha=self.rev,
                                                                   artifact_digest=request["artifactDigest"]),
                       integrity=dict(event_id=str(i)), observation=dict(attributes=attrs, result="success"),
                       runtime=dict(operation_id=request["operationID"], invocation_id=f"call-{i}"),
                       feature_passport=dict(passport_id="pass", feature_id="gate", version="1", probe_id=name,
                                             digest=self.plan["passport_digest"]))
            stamp = self.write(root + f"events/event-{i}.json", raw)
            report["events"].append(dict(sequence=i, element=name, probe=name, digest=stamp,
                                         eventID=str(i), invocationID=f"call-{i}"))
            if gap and i == 3:
                continue
            row = dict(sequence=i, boundary=boundary, field=field)
            if value == ("deny", "deny", "closed")[i - 1]:
                report["matches"].append(dict(row, value=value))
            else:
                report["status"] = "inconsistent"
                report["findings"].append(dict(row, observed=value, reason="mismatch"))
        self.write(root + "use.json", report)

    def test_observation_and_report_versions_are_integers(self):
        self.journal(["deny", "deny", "closed"])
        name = "operations/example/use.json"
        report = decode((self.root / name).read_bytes())
        self.write(name, dict(report, schemaVersion=True))
        with self.assertRaisesRegex(ValueError, "report context"):
            self.run_export()
        event_path = "operations/example/events/event-1.json"
        event = decode((self.root / event_path).read_bytes())
        report["events"][0]["digest"] = self.write(event_path, dict(event, schema_version=1.0))
        self.write(name, report)
        with self.assertRaisesRegex(ValueError, "event context"):
            self.run_export()

    def test_refusal_without_use_report_keeps_decision_unassessed(self):
        self.journal(["deny"])
        root = self.root / "operations/example"
        (root / "use.json").unlink()
        request = decode((root / "request.json").read_bytes())
        request["expected"] = dict(failure="invalid", unchanged="idle")
        self.write("operations/example/request.json", request)
        effects = dict(label="idle", renders=0, writes=0)
        self.write("operations/example/effects.json", effects)
        self.write("operations/example/refusal.json", dict(
            outcome="refused", failure="invalid", effects=effects,
            decisionDigest=pin((root / "events/event-1.json").read_bytes())))
        for display, value in (([], None), (["decision=deny"], "deny")):
            with self.subTest(display=display):
                self.scope["display"] = display
                row = self.run_export()["observations"][0]
                self.assertEqual(row["delivery"], "refused")
                self.assertEqual(row["values"], {"decision": value})
                self.assertEqual(row["verdicts"], {})

    def test_input_substitution_and_wrong_return_are_distinct(self):
        self.journal(["deny", "allow", "closed"])
        row = self.run_export()["observations"][0]
        self.assertEqual((row["delivery"], row["verdicts"]["output"]), ("changed", "match"))
        self.journal(["deny", "deny", "open"])
        row = self.run_export()["observations"][0]
        self.assertEqual((row["delivery"], row["verdicts"]["output"]), ("received", "mismatch"))

    def test_equal_codes_do_not_repair_crossed_events_or_another_build(self):
        self.journal(["deny", "deny", "closed"], wrong_parent=True)
        with self.assertRaises(ValueError):
            self.run_export()
        self.journal(["deny", "deny", "closed"])
        self.scope["artifact"] = "e" * 64
        with self.assertRaises(ValueError):
            self.run_export()

    def test_gap_preserves_raw_output_without_inferring_delivery(self):
        self.journal(["deny", "deny", "closed"], gap=True)
        self.assertIsNone(self.run_export()["observations"][0]["values"]["output"])
        self.scope["display"] = ["decision=closed", "output=open"]
        self.assertIsNone(self.run_export()["observations"][0]["values"]["output"])
        self.scope["display"] = ["output=closed"]
        row = self.run_export()["observations"][0]
        self.assertEqual(row["delivery"], "unavailable")
        self.assertEqual(row["values"]["output"], "closed")
        self.assertNotIn("output", row["verdicts"])
        shutil.copytree(self.root / "operations/example", self.root / "operations/reused")
        self.scope["cases"].append("reused")
        with self.assertRaises(ValueError):
            self.run_export()

    def test_missing_output_preserves_the_observed_handoff(self):
        self.journal(["deny", "deny", "closed"])
        name = "operations/example/use.json"
        report = decode((self.root / name).read_bytes())
        (self.root / "operations/example/events/event-3.json").unlink()
        report["events"].pop()
        report["matches"].pop()
        report["findings"].append(dict(sequence=3, boundary="output", reason="missing_event"))
        report["status"] = "missing_evidence"
        self.write(name, report)
        row = self.run_export()["observations"][0]
        self.assertEqual(row["delivery"], "received")
        self.assertEqual(row["values"], {"decision": "deny", "consumer": "deny"})

    def test_required_probe_cannot_become_optional(self):
        self.passport["spec"]["evidence"]["probes"][1]["required"] = False
        self.seal()
        with self.assertRaises(ValueError):
            self.run_export()

    def test_owner_needs_a_member_edge_and_its_own_entry_for_the_operation(self):
        self.configure(owner=True)
        self.assertEqual(self.run_export()["roles"]["binding"]["element"], "setup")
        self.journal(["deny", "allow", "closed"])
        source = dict(symbol="Gate.callAsFunction", path=str(self.root / self.path), line=5, column=5)
        hit = dict(operation=7, code=23, source=source, digest=self.snapshot["catalogDigest"])
        name = "operations/example/entries.json"
        self.write(name, dict(operation=7, hits=[hit]))
        observation = self.run_export()["observations"][0]
        self.assertTrue(observation["owner_entry"])
        self.assertEqual(observation["delivery"], "changed")
        self.write(name, dict(operation=7, hits=[dict(hit, operation=8)]))
        with self.assertRaises(ValueError):
            self.run_export()
        self.scope["cases"] = []
        self.graph["relationships"][0]["target"] = "s:Different"
        with self.assertRaises(ValueError):
            self.run_export()

    def test_wrong_verdict_cannot_hide_substituted_code(self):
        self.journal(["deny", "allow", "closed"])
        name = "operations/example/use.json"
        report = decode((self.root / name).read_bytes())
        report["findings"] = []
        report["status"] = "consistent"
        report["matches"].append(dict(sequence=2, boundary="consumer_input", field="input", value="allow"))
        self.write(name, report)
        with self.assertRaises(ValueError):
            self.run_export()


if __name__ == "__main__":
    unittest.main()
