import CatalogModel
import Foundation
import SpecEvidence
import SpecLink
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

private extension ObservedFixture {
    func report(_ load: () throws -> [Data]) throws -> UseReport {
        try SelectionUse.report(workspace: root, passport: passport, mapping: mapping,
                                request: request, usePlan: plan, observations: load)
    }

    /// Synthetic events for the stronger scope. The inserted input and both
    /// links are test data, never evidence derived from the legacy journal.
    func syntheticEvents() throws -> [Data] {
        let folder = root.deletingLastPathComponent().appendingPathComponent("Selection")
        return try (1...6).map { index in
            let old = try Data(contentsOf: folder.appendingPathComponent("event-\(min(index, 5)).json"))
            var packet = try changing(old, "feature_passport.digest", to: Catalog.sha256(passport))
            packet = try changing(packet, "feature_passport.version", to: "0.4.0")
            packet = try changing(packet, "runtime.operation_id", to: "probe-test")
            packet = try changing(packet, "delivery.environment", to: "local")
            packet = try changing(packet, "delivery.artifact_digest", to: "sha256:" + String(repeating: "a", count: 64))
            if index < 4 { return packet }
            var fields = try #require((JSONSerialization.jsonObject(with: packet) as? [String: Any])?["observation"]
                                      as? [String: Any])
            var attributes = try #require(fields["attributes"] as? [String: String])
            if index == 4 {
                attributes["result_kind"] = "route"
                attributes["selected_candidate_reference"] = "candidate:1:route"
                attributes["selected_component_id"] = "coast"
                attributes["selected_element_id"] = "route-check"
            } else {
                attributes["source_path"] = "Sources/RouteDemo/ObservedRoute.swift"
                attributes["source_symbol"] = index == 5 ? "ObservedRoute.respond" : "ObservedRoute.run"
                attributes["trace_sequence"] = String(index)
                attributes[index == 5 ? "decision_event_id" : "consumer_event_id"] = "selection-event-\(index - 1)"
                if index == 5 {
                    packet = try changing(packet, "implementation_element_id", to: "route-consumer")
                    packet = try changing(packet, "feature_passport.probe_id", to: "demo.route.input")
                } else {
                    packet = try changing(packet, "runtime.invocation_id", to: "selection-call-6")
                    packet = try changing(packet, "integrity.event_id", to: "selection-event-6")
                    packet = try changing(packet, "integrity.idempotency_key", to: "selection-event-6")
                }
            }
            fields["attributes"] = attributes
            return try changing(packet, "observation", to: fields)
        }
    }
}

/// Keep the synthetic passport and route attempts. Replace the final chain
/// with the typed event IDs produced by one invocation, omitting the lost input.
@Test
func aDroppedArgumentLeavesAnEvidenceGapAtTheRightBoundary() async throws {
    let queue = AsyncStream<DecisionSample>.makeStream()
    let recording = DecisionRecording<UInt32, UInt32, UInt32>(
        decision: { $0 }, input: { $0 }, output: { $0 },
        offer: { sample in
            if case .input = sample.point.link { return false }
            queue.continuation.yield(sample)
            return true
        }, dropped: { _ in })
    let value = await DecisionFlow.observeAsync(recording, decide: { 1 }, bind: { $0 }, consume: { $0 })
    queue.continuation.finish()
    #expect(value == 1)
    var samples: [DecisionSample] = []
    for await sample in queue.stream { samples.append(sample) }
    try #require(samples.count == 2)
    guard case .decision(let choice) = samples[0].point.link,
          case .output(let result, after: let input) = samples[1].point.link else {
        Issue.record("Expected exactly choice and result")
        return
    }
    #expect(input.callID == choice.callID && input.callID == result.callID)
    #expect(input.operationID == recording.operationID)
    var f = try ObservedFixture()
    var events = try f.syntheticEvents()
    f.request = try changing(f.request, "operationID", to: recording.operationID.uuidString)
    events = try events.map { try changing($0, "runtime.operation_id", to: recording.operationID.uuidString) }
    events[3] = try changing(events[3], "integrity.event_id", to: choice.eventID.uuidString)
    events[5] = try changing(events[5], "integrity.event_id", to: result.eventID.uuidString)
    events[5] = try changing(events[5], "observation.attributes.consumer_event_id", to: input.eventID.uuidString)
    events.remove(at: 4)
    let report = try f.report { events }
    #expect(report.status == .missingEvidence)
    #expect(report.findings.map(\.boundary) == [.consumerInput])
    #expect(report.findings.map(\.reason) == [.missingEvent])
    #expect(!report.matches.contains { $0.boundary == .output })
}

@Test
func structuredUseRetainsTheContradictionAndGap() throws {
    let f = try ObservedFixture()
    var events = try f.syntheticEvents()
    let report = try f.report { events }
    #expect(report.schemaVersion == 1)
    #expect(report.status == .consistent)
    #expect(report.lastObserved == .output)
    #expect(report.mode == "provider_reported" && report.admission == "not_evaluated")
    #expect(report.context.passport.digest == Catalog.sha256(f.passport))
    #expect(report.context.planDigest == Catalog.sha256(f.plan))
    #expect(report.context.requestDigest == Catalog.sha256(f.request))
    #expect(report.events.map(\.digest) == events.map(Catalog.sha256))
    #expect(try f.report { events.reversed() } == report)
    events[4] = try changing(events[4], "observation.attributes.selected_component_id", to: "valley")
    let masked = try f.report { events }
    #expect(masked.status == .inconsistent && masked.findings.count == 1)
    #expect(masked.lastObserved == .output)
    let choices = masked.matches.filter { $0.field == "selected_component_id" }
    #expect(choices.map(\.boundary) == [.decision, .output])
    #expect(choices.map(\.value) == ["coast", "coast"])
    events.removeLast()
    let mixed = try f.report { events }
    #expect(mixed.status == .inconsistent)
    #expect(mixed.findings.map(\.boundary) == [.consumerInput, .output])
    #expect(mixed.findings.map(\.reason) == [.mismatch, .missingEvent])
    #expect(mixed.findings.first?.expected == "coast" && mixed.findings.first?.observed == "valley")
    #expect(mixed.lastObserved == .consumerInput)
    #expect(try f.report { events.reversed() } == mixed)
    events[4] = try changing(events[4], "observation.attributes.selected_component_id", to: "private-text")
    let safe = try JSONEncoder().encode(f.report { events })
    #expect(!String(decoding: safe, as: UTF8.self).contains("private-text"))
}

@Test
func structuredUseChecksPinsAndProfileBeforeReading() throws {
    var f = try ObservedFixture()
    let gap = try f.report { [] }
    #expect(gap.status == .missingEvidence && gap.lastObserved == nil)
    #expect(gap.findings.compactMap(\.sequence) == Array(1...6))
    f.plan = try changing(f.plan, "profile", to: "another_v1")
    func unexpected() -> [Data] {
        Issue.record("Opened an unrequested journal")
        return []
    }
    #expect(throws: Catalog.Problem.self) { try f.report(unexpected) }
    try f.pin()
    let unsupported = try f.report(unexpected)
    #expect(unsupported.status == .unsupported && unsupported.events.isEmpty)
    #expect(unsupported.findings.first?.reason == .unsupportedProfile)
    f.plan = try changing(f.plan, "binding_id", to: "different")
    try f.pin()
    #expect(throws: Catalog.Problem.self) { try f.report(unexpected) }
}

@Test
func structuredUseWillNotInferValuesThroughAnUnverifiedLink() throws {
    let f = try ObservedFixture()
    var events = try f.syntheticEvents()
    events[5] = try changing(events[5], "observation.attributes.selected_component_id", to: "valley")
    events[4] = try changing(events[4], "observation.attributes.decision_event_id", to: "foreign")
    let crossed = try f.report { events }
    #expect(crossed.status == .inconsistent && crossed.findings.map(\.reason) == [.brokenLink])
    events.remove(at: 4)
    let partial = try f.report { events }
    #expect(partial.status == .missingEvidence && partial.lastObserved == .output)
    #expect(partial.findings.map(\.boundary) == [.consumerInput])
    #expect(partial.findings.first?.observed == nil)
    let duplicate = events + [events[0]]
    #expect(throws: Catalog.Problem.self) { try f.report { duplicate } }
    events[0] = try changing(events[0], "delivery.artifact_digest", to: "sha256:" + String(repeating: "b", count: 64))
    #expect(throws: Catalog.Problem.self) { try f.report { events } }
}

@Test
func structuredUseDistinguishesUnknownPrefixFromLostLaterAttempt() throws {
    let f = try ObservedFixture()
    var events = try f.syntheticEvents()
    events[4] = try changing(events[4], "observation.attributes.selected_component_id", to: "valley")
    let later = try f.report { events.enumerated().compactMap { $0.offset == 2 ? nil : $0.element } }
    #expect(later.status == .inconsistent)
    #expect(later.findings.map(\.reason) == [.missingEvent, .mismatch])
    let earlier = try f.report { Array(events.dropFirst()) }
    #expect(earlier.status == .missingEvidence)
    #expect(!earlier.matches.contains { $0.field == "selected_component_id" })
}

@Test
func theStructuredHostRequiresEverySelectedProbe() throws {
    var f = try ObservedFixture()
    let text = String(decoding: f.passport, as: UTF8.self)
    let changed = text.replacingOccurrences(of: #""required": true"#, with: #""required": false"#)
    #expect(changed != text)
    f.passport = Data(changed.utf8)
    try f.pin()
    #expect(throws: (any Error).self) {
        try f.report {
            Issue.record("Loaded observations without required probes")
            return []
        }
    }
}
