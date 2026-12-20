import CatalogModel
import Foundation

/// Agreement of a provider's attempts, rule and final application report for one operation.
public struct SelectionUse: Encodable, Equatable, Sendable {
    public struct Event: Encodable, Equatable, Sendable {
        public let sequence: Int
        public let probe, element, eventID, invocationID, digest: String
    }

    public struct Attempt: Encodable, Equatable, Sendable {
        public let event: Event
        public let component, outcome, reference: String
    }

    public struct Final: Encodable, Equatable, Sendable {
        public let event: Event
        public let kind: String
        public let selectedReference, selectedComponent, selectedElement: String?
    }

    public let status = "consistent"
    public let requestDigest: String
    public let attempts: [Attempt]
    public let decision: SelectionDecision
    public let final: Final

    public static func verify(workspace: URL, passport: Data, mapping: Data, request: Data,
                              observations: [Data]) throws -> Self {
        let operation = try DecisionOperation(workspace: workspace, passport: passport, mapping: mapping,
                                              request: request, observations: observations)
        // DecisionOperation already checked the original request for duplicate keys.
        struct Request: Decodable { let selectionPlan: SelectionPlan? }
        guard let plan = try JSONDecoder().decode(Request.self, from: request).selectionPlan else {
            throw Catalog.Problem("Expected selectionPlan from the operation configuration")
        }
        let roles = try plan.resolve(in: operation.catalog, passport: passport)
        let trace = try SelectionTrace(operation.events, count: plan.attempts.count + 2)
        func source(_ sequence: Int, element: String) throws -> (ObservedEvent, Event) {
            guard let role = roles[element] else { throw Catalog.Problem("Unbound element \(element)") }
            let event = try trace.event(sequence, element: element, probe: role.probe)
            try event.checkSource(contract: role.contract, anchor: role.anchor)
            guard let invocationID = event.packet.runtime?.invocationID else {
                throw MissingSelectionEvidence("invocation_id for \(element)")
            }
            return (event, Event(sequence: sequence, probe: role.probe, element: element,
                                 eventID: event.packet.integrity.eventID, invocationID: invocationID,
                                 digest: event.digest))
        }
        let attempts = try plan.attempts.enumerated().map { index, planned in
            let (event, identity) = try source(index + 1, element: planned.element)
            try event.require("invocation_order", equals: String(index))
            try event.require("component_id", equals: planned.component)
            let outcome = try event.required("candidate_outcome")
            guard outcome == "route" || outcome == "no_path" else {
                throw Catalog.Problem("Unknown candidate_outcome for attempt \(index)")
            }
            return Attempt(event: identity, component: planned.component, outcome: outcome,
                           reference: "candidate:\(index):\(outcome)")
        }
        let site = operation.catalog.sites[0]
        let rule = try trace.event(attempts.count + 1, element: site.element, probe: site.probe)
        try rule.require("ordered_candidate_references", equals: attempts.map(\.reference).joined(separator: ";"))
        let first = attempts.first { $0.outcome == "route" }
        try rule.require("rule_match", equals: first == nil ? "no_match" : "matched")
        try rule.require("selection_decision", equals: first == nil ? "no_route" : "first_available")
        let decision = try operation.decision()

        let (output, identity) = try source(attempts.count + 2, element: plan.finalElement)
        let final = try Final.check(output, identity: identity, first: first)
        return SelectionUse(requestDigest: Catalog.sha256(request), attempts: attempts, decision: decision, final: final)
    }
}

private extension SelectionUse.Final {
    static func check(_ output: ObservedEvent, identity: SelectionUse.Event,
                      first: SelectionUse.Attempt?) throws -> Self {
        let fields = output.packet.observation.attributes
        let kind = first == nil ? "no_path" : "route"
        try output.require("result_kind", equals: kind)
        if let first {
            try output.require("selected_candidate_reference", equals: first.reference)
            try output.require("selected_component_id", equals: first.component)
            try output.require("selected_element_id", equals: first.event.element)
        } else if let key = fields.keys.sorted().first(where: { $0.hasPrefix("selected_") }) {
            throw Catalog.Problem("Unexpected \(key) for no_path")
        }
        return Self(event: identity, kind: kind, selectedReference: fields["selected_candidate_reference"],
                    selectedComponent: fields["selected_component_id"], selectedElement: fields["selected_element_id"])
    }
}
