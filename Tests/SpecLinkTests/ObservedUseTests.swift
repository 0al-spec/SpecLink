import CatalogModel
import Foundation
import SpecEvidence
import Testing

private struct ObservedFixture {
    let root: URL
    var passport, mapping, request, plan: Data

    init() throws {
        let base = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Examples/Route")
        root = base.appendingPathComponent("Workspace")
        passport = try Data(contentsOf: base.appendingPathComponent("Observed/passport.json"))
        mapping = try Data(contentsOf: base.appendingPathComponent("mapping.json"))
        plan = try Data(contentsOf: base.appendingPathComponent("Observed/plan.json"))
        let template = try String(contentsOf: base.appendingPathComponent("Observed/request.json.in"), encoding: .utf8)
        request = Data(template.replacingOccurrences(of: "@OPERATION@", with: "probe-test")
            .replacingOccurrences(of: "@ARTIFACT@", with: String(repeating: "a", count: 64)).utf8)
    }

    mutating func pin() throws {
        plan = try changing(plan, "passport_digest", to: Catalog.sha256(passport))
        request = try changing(request, "usePlanDigest", to: Catalog.sha256(plan))
    }

    func replay(_ load: () throws -> [Data]) throws -> SelectionUse {
        try SelectionUse.verifyObserved(workspace: root, passport: passport, mapping: mapping,
                                        request: request, usePlan: plan, observations: load)
    }

    func rejectBeforeLoading() {
        #expect(throws: Catalog.Problem.self) {
            try replay {
                Issue.record("Loaded events for an invalid plan")
                return []
            }
        }
    }
}

@Test
func distinguishMissingObservationsFromMissingOrChangedPins() throws {
    var f = try ObservedFixture()
    let missing = #expect(throws: MissingDecisionEvidence.self) { try f.replay { [] } }
    #expect(missing?.description.contains("trace_sequence 1") == true)
    #expect(throws: Catalog.Problem.self) {
        try SelectionUse.verify(workspace: f.root, passport: f.passport, mapping: f.mapping,
                                request: f.request, observations: [])
    }
    f.plan.append(0x20)
    f.rejectBeforeLoading()
    f.request = try changing(f.request, "usePlanDigest", to: nil)
    f.rejectBeforeLoading()
}

@Test(arguments: [
    ("profile", "unknown_v1"), ("scope", "output_agreement"), ("binding_id", "elsewhere"),
    ("criterion_id", "another-criterion"), ("consumer.element_id", "candidate-selection"),
    ("consumer.element_id", "route-output"), ("consumer.element_id", "route-check"),
    ("consumer.probe_id", "demo.route.result"), ("decision.probe_id", "demo.route.input"),
    ("output.probe_id", "demo.route.input"), ("output.element_id", "route-consumer")
])
func rejectRepinnedIncompatiblePlan(_ field: String, _ value: String) throws {
    var f = try ObservedFixture()
    f.plan = try changing(f.plan, field, to: value)
    try f.pin()
    f.rejectBeforeLoading()
}

@Test(arguments: [
    (#""relation": "consumes""#, #""relation": "evaluates""#),
    (#""decision_event_id""#, #""parent_id""#),
    (#""consumer_event_id""#, #""previous_id""#),
    (#""selected_component_id""#, #""component_name""#),
    (#""trace_sequence""#, #""trace_index""#),
    (#""invocation_id""#, #""session_id""#)
])
func requireDeclaredFlowEvenAfterRepinning(_ old: String, _ new: String) throws {
    var f = try ObservedFixture()
    let source = String(decoding: f.passport, as: UTF8.self)
    #expect(source.contains(old))
    f.passport = Data(source.replacingOccurrences(of: old, with: new).utf8)
    try f.pin()
    f.rejectBeforeLoading()
}
