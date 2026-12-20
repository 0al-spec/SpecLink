import CatalogModel
import Foundation
import SpecEvidence
import Testing

private struct SelectionFixture {
    let workspace: URL
    let passport, mapping, request: Data
    var events: [Data]

    init() throws {
        let base = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Examples/Route")
        workspace = base.appendingPathComponent("Workspace")
        func file(_ path: String) throws -> Data { try Data(contentsOf: base.appendingPathComponent(path)) }
        passport = try file("passport.json")
        mapping = try file("mapping.json")
        request = try file("Selection/request.json")
        events = try (1...5).map { try file("Selection/event-\($0).json") }
    }

    mutating func attribute(_ position: Int, _ key: String, _ value: String?) throws {
        events[position] = try changing(events[position], "observation.attributes." + key, to: value)
    }

    func verify(plan: Data? = nil) throws -> SelectionUse {
        try SelectionUse.verify(workspace: workspace, passport: passport, mapping: mapping,
                                request: plan ?? request, observations: events)
    }

    func withRepinnedPassport(_ edit: (inout [[String: Any]]) throws -> Void) throws -> SelectionUse {
        typealias Object = [String: Any]
        let root = try #require(JSONSerialization.jsonObject(with: passport) as? Object)
        let spec = try #require(root["spec"] as? Object)
        let implementation = try #require(spec["implementation"] as? Object)
        var elements = try #require(implementation["elements"] as? [Object])
        try edit(&elements)
        let changed = try changing(passport, "spec.implementation.elements", to: elements)
        let packets = try events.map { try changing($0, "feature_passport.digest", to: Catalog.sha256(changed)) }
        return try SelectionUse.verify(workspace: workspace, passport: changed, mapping: mapping,
                                       request: request, observations: packets)
    }
}

@Test
func selectionRolesMustBelongToTheDeclaredComposition() throws {
    let f = try SelectionFixture()
    #expect(try f.withRepinnedPassport { _ in }.status == "consistent")
    for key in ["invokes", "evaluates", "order", "test"] {
        #expect(throws: Catalog.Problem.self) {
            try f.withRepinnedPassport { elements in
                let idx = try #require(elements.firstIndex { $0["id"] as? String == "route-output" })
                var edges = try #require(elements[idx]["uses"] as? [[String: Any]])
                switch key {
                case "invokes": edges.removeFirst()
                case "evaluates": edges[edges.count - 1]["element_id"] = "route-check"
                case "order": edges[1]["invocation_order"] = 0
                default: elements[idx]["role"] = "test"
                }
                elements[idx]["uses"] = edges
            }
        }
    }
}

@Test
func applicationUsesFirstAvailableInTraceOrder() throws {
    var f = try SelectionFixture()
    let report = try f.verify()
    #expect(report.status == "consistent")
    #expect(report.decision.admission == "not_evaluated")
    #expect(report.decision.verdict == "matched_untrusted")
    #expect(report.decision.mode == "provider_reported")
    #expect(report.requestDigest == Catalog.sha256(f.request))
    #expect(report.attempts.map(\.reference) == ["candidate:0:no_path", "candidate:1:route", "candidate:2:route"])
    #expect(report.attempts.map(\.event.digest) == f.events.prefix(3).map(Catalog.sha256))
    #expect(report.decision.observationDigest == Catalog.sha256(f.events[3]))
    #expect(report.final.event.digest == Catalog.sha256(f.events[4]))
    #expect(report.final.selectedReference == report.attempts[1].reference)
    #expect(report.final.selectedElement == "route-check")
    #expect(report.final.selectedComponent == "coast")
    f.events.reverse()
    #expect(try f.verify() == report)
}

@Test
func anUnchangedRuleCanStillHaveTheWrongApplicationResult() throws {
    var f = try SelectionFixture()
    func decision(_ f: SelectionFixture) throws -> SelectionDecision {
        try SelectionDecision.read(workspace: f.workspace, passport: f.passport, mapping: f.mapping,
                                   request: f.request, observations: f.events)
    }
    let original = try decision(f)
    for (reference, component) in [("candidate:9:route", "coast"), ("candidate:2:route", "valley")] {
        try f.attribute(4, "selected_candidate_reference", reference)
        try f.attribute(4, "selected_component_id", component)
        #expect(try decision(f) == original)
        #expect(throws: Catalog.Problem.self) { try f.verify() }
    }
}

@Test
func noRouteRequiresNoSelectionFields() throws {
    var f = try SelectionFixture()
    for i in 1...2 { try f.attribute(i, "candidate_outcome", "no_path") }
    try f.attribute(3, "ordered_candidate_references", "candidate:0:no_path;candidate:1:no_path;candidate:2:no_path")
    try f.attribute(3, "rule_match", "no_match")
    try f.attribute(3, "selection_decision", "no_route")
    try f.attribute(4, "result_kind", "no_path")
    let keys = ["selected_candidate_reference", "selected_component_id", "selected_element_id"]
    for key in keys {
        var withSelection = f
        for other in keys where other != key { try withSelection.attribute(4, other, nil) }
        try withSelection.attribute(4, key, "")
        #expect(throws: Catalog.Problem.self) { try withSelection.verify() }
    }
    for key in keys { try f.attribute(4, key, nil) }
    let report = try f.verify()
    #expect(report.final.kind == "no_path")
    #expect(report.final.selectedReference == nil)
    try f.attribute(3, "rule_match", "matched")
    #expect(throws: Catalog.Problem.self) { try f.verify() }
}

@Test(arguments: 0...4)
func missingEventsDoNotBecomeAContradiction(_ index: Int) throws {
    var f = try SelectionFixture()
    f.events.remove(at: index)
    #expect(throws: MissingSelectionEvidence.self) { try f.verify() }
}

@Test(arguments: [(1, "candidate_outcome"), (3, "rule_match"), (3, "ordered_candidate_references"),
                  (4, "selected_candidate_reference"), (4, "selected_component_id"), (4, "selected_element_id")])
func reportMissingSelectionAttribute(_ position: Int, _ key: String) throws {
    var f = try SelectionFixture()
    try f.attribute(position, key, nil)
    let error = #expect(throws: MissingSelectionEvidence.self) { try f.verify() }
    #expect(error?.description.contains(key) == true)
}

@Test(arguments: [
    (0, "invocation_order", "1"), (0, "trace_sequence", "01"), (0, "component_id", "coast"),
    (1, "trace_sequence", "1"), (0, "candidate_outcome", "route"), (1, "candidate_outcome", "unknown"),
    (0, "source_symbol", "wrong"), (1, "scenario_id", "unrelated"),
    (3, "ordered_candidate_references", "candidate:1:route"), (3, "rule_match", "no_match"),
    (3, "selection_decision", "no_route"), (4, "result_kind", "no_path"),
    (4, "selected_element_id", "route-output"), (4, "selected_component_id", "valley"),
    (4, "source_path", "elsewhere.swift"), (4, "contract_ref_id", "unrelated")
])
func rejectInconsistentSelection(_ index: Int, _ key: String, _ value: String) throws {
    var f = try SelectionFixture()
    try f.attribute(index, key, value)
    #expect(throws: Catalog.Problem.self) { try f.verify() }
}

@Test(arguments: [
    "runtime.operation_id", "runtime.invocation_id", "integrity.event_id", "integrity.idempotency_key",
    "delivery.artifact_digest", "delivery.git_sha", "delivery.environment", "feature_passport.digest",
    "feature_passport.probe_id", "implementation_element_id", "observation.result"
])
func rejectMixedOrReusedEventIdentity(_ field: String) throws {
    var f = try SelectionFixture()
    let value = ["runtime.invocation_id": "selection-call-1", "integrity.event_id": "selection-event-1",
                 "integrity.idempotency_key": "selection-event-1", "observation.result": "neutral"][field] ?? "foreign"
    f.events[4] = try changing(f.events[4], field, to: value)
    #expect(throws: Catalog.Problem.self) { try f.verify() }
}

@Test
func requirePlanAndRejectReorderedJournalEvenWhenInternallyConsistent() throws {
    var f = try SelectionFixture()
    let absent = try changing(f.request, "selectionPlan", to: nil)
    #expect(throws: Catalog.Problem.self) { try f.verify(plan: absent) }
    let empty = try changing(f.request, "selectionPlan.attempts", to: [])
    #expect(throws: Catalog.Problem.self) { try f.verify(plan: empty) }
    try f.attribute(1, "component_id", "valley")
    try f.attribute(2, "component_id", "coast")
    try f.attribute(4, "selected_component_id", "valley")
    #expect(throws: Catalog.Problem.self) { try f.verify() }
}
