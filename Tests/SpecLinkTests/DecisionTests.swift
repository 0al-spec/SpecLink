import CatalogModel
import Foundation
import SpecEvidence
import Testing

private struct DecisionFixture {
    let root: URL
    let passport, mapping, request, selected: Data

    init() throws {
        let base = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Examples/Route")
        root = base.appendingPathComponent("Workspace")
        passport = try Data(contentsOf: base.appendingPathComponent("passport.json"))
        mapping = try Data(contentsOf: base.appendingPathComponent("mapping.json"))
        request = try Data(contentsOf: base.appendingPathComponent("Decision/request.json"))
        selected = try Data(contentsOf: base.appendingPathComponent("Decision/selected.json"))
    }

    func read(_ packets: [Data], passport: Data? = nil, request: Data? = nil) throws -> SelectionDecision {
        try SelectionDecision.read(workspace: root, passport: passport ?? self.passport, mapping: mapping,
                                   request: request ?? self.request, observations: packets)
    }
}

private typealias Object = [String: Any]

private func changing(_ bytes: Data, _ path: String, to value: Any?) throws -> Data {
    func replace(_ object: Object, _ keys: ArraySlice<String>) throws -> Object {
        var result = object
        let first = try #require(keys.first)
        let previous = try #require(object[first])
        if keys.count == 1 {
            result[first] = value
        } else {
            result[first] = try replace(#require(previous as? Object), keys.dropFirst())
        }
        return result
    }
    let input = try #require(JSONSerialization.jsonObject(with: bytes) as? Object)
    let output = try replace(input, path.components(separatedBy: ".")[...])
    return try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys])
}

@Test
func successfulOperationCanReportNoMatch() throws {
    let f = try DecisionFixture()
    let found = try f.read([f.selected])
    #expect(found.decision == "coast")
    #expect(found.ruleMatch == "matched")
    #expect(found.criterion == "deterministic-selection")
    #expect(found.observationDigest == Catalog.sha256(f.selected))
    #expect(found.identity.passport.digest == Catalog.sha256(f.passport))
    #expect(found.admission == "not_evaluated")
    #expect(found.verdict == "matched_untrusted")
    let noMatch = try changing(f.selected, "observation.attributes.rule_match", to: "no_match")
    let fallback = try changing(noMatch, "observation.attributes.selection_decision", to: "no_route")
    let unavailable = try f.read([fallback])
    #expect(unavailable.result == "success")
    #expect(unavailable.ruleMatch == "no_match")
    #expect(unavailable.decision == "no_route")
    #expect(unavailable.observationDigest != found.observationDigest)
}

@Test
func requireUniqueDecisionAndExplicitOutcome() throws {
    let f = try DecisionFixture()
    #expect(throws: Catalog.Problem.self) { try f.read([]) }
    #expect(throws: Catalog.Problem.self) { try f.read([f.selected, f.selected]) }
    let entry = try changing(f.selected, "observation.attributes.selection_decision", to: nil)
    #expect(throws: Catalog.Problem.self) { try f.read([entry]) }
    let duplicate = Data(String(decoding: f.selected, as: UTF8.self)
        .replacingOccurrences(of: #""selection_decision":"#, with: #""selection_decision":"x","selection_decision":"#).utf8)
    try #require(duplicate != f.selected)
    #expect(throws: Catalog.Problem.self) { try f.read([duplicate]) }
}

@Test(arguments: ["runtime.operation_id", "delivery.artifact_digest", "delivery.git_sha",
                  "feature_passport.passport_id", "feature_passport.digest", "feature_passport.probe_id",
                  "implementation_element_id", "observation.result", "runtime.invocation_id",
                  "integrity.event_id"] +
                 ["contract_ref_id", "source_repository", "source_revision", "source_path", "source_symbol",
                  "spec_id", "spec_digest", "scenario_id", "spec_review_state", "rule_id", "rule_match",
                  "selection_decision"].map { "observation.attributes." + $0 })
func rejectMismatchesAndIncompleteReports(_ field: String) throws {
    let f = try DecisionFixture()
    let value = ["observation.attributes.selection_decision", "runtime.invocation_id", "integrity.event_id"]
        .contains(field) ? " " : (field == "observation.result" ? "neutral" : "other")
    let changed = try changing(f.selected, field, to: value)
    #expect(throws: Catalog.Problem.self) { try f.read([changed]) }
}

@Test
func validateIndependentDecisionRequest() throws {
    let f = try DecisionFixture()
    for (key, value) in [("operationID", "another"), ("ruleID", "different"), ("artifactDigest", Catalog.sha256(Data()))] {
        let request = try changing(f.request, key, to: value)
        #expect(throws: Catalog.Problem.self) { try f.read([f.selected], request: request) }
    }
    for (key, invalid, packetKey) in [("operationID", " ", "runtime.operation_id"),
                                      ("artifactDigest", "sha256:0", "delivery.artifact_digest"),
                                      ("ruleID", " ", "observation.attributes.rule_id")] {
        let request = try changing(f.request, key, to: invalid)
        let packet = try changing(f.selected, packetKey, to: invalid)
        #expect(throws: Catalog.Problem.self) { try f.read([packet], request: request) }
    }
}

@Test
func requireDecisionEvenWhenAnotherProbeReportsSuccess() throws {
    let f = try DecisionFixture()
    let root = try #require(JSONSerialization.jsonObject(with: f.passport) as? Object)
    let spec = try #require(root["spec"] as? Object)
    let evidence = try #require(spec["evidence"] as? Object)
    var probes = try #require(evidence["probes"] as? [Object])
    var extra = try #require(probes.first)
    extra["id"] = "demo.other"
    extra.removeValue(forKey: "element_ids")
    probes.append(extra)
    let passport = try changing(f.passport, "spec.evidence.probes", to: probes)
    let selected = try changing(f.selected, "feature_passport.digest", to: Catalog.sha256(passport))
    var other = try changing(selected, "feature_passport.probe_id", to: "demo.other")
    other = try changing(other, "implementation_element_id", to: nil)
    other = try changing(other, "integrity.event_id", to: "event-2")
    other = try changing(other, "integrity.idempotency_key", to: "key-2")
    other = try changing(other, "runtime.invocation_id", to: "call-2")
    let found = try f.read([other, selected], passport: passport)
    #expect(found.observationDigest == Catalog.sha256(selected))
    #expect(throws: Catalog.Problem.self) { try f.read([other], passport: passport) }
    let foreign = try changing(other, "runtime.operation_id", to: "another")
    #expect(throws: Catalog.Problem.self) { try f.read([selected, foreign], passport: passport) }
}
