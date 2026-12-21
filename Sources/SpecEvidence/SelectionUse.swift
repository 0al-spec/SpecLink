import CatalogModel
import Foundation

/// Agreement of a provider's attempts, rule and final application report for one operation.
public struct SelectionUse: Encodable, Equatable, Sendable {
    public typealias Event = DecisionEvent

    public struct Use: Encodable, Equatable, Sendable {
        public let profile, scope, planDigest: String
        public let delivery: DecisionDelivery
        public let decisionValue, consumerInput: Value
        public let decisionEventID, consumerEventID: String
    }

    public struct Attempt: Encodable, Equatable, Sendable {
        public let event: Event
        public let component, outcome, reference: String
    }

    public typealias Final = Value
    public struct Value: Encodable, Equatable, Sendable {
        public let event: Event
        public let kind: String
        public let selectedReference, selectedComponent, selectedElement: String?
    }

    public let status = "consistent"
    public let requestDigest: String
    public let attempts: [Attempt]
    public let decision: SelectionDecision
    public let final: Final
    public let use: Use?

    public static func verify(workspace: URL, passport: Data, mapping: Data, request: Data,
                              observations: [Data]) throws -> Self {
        let replay = try RouteReplay(workspace: workspace, passport: passport,
                                     mapping: mapping, request: request, usePlan: nil)
        return try replay.verify(observations)
    }

    /// Resolve the requested scope and passport roles before opening any journal.
    public static func verifyObserved(workspace: URL, passport: Data, mapping: Data, request: Data,
                                      usePlan: Data, observations: () throws -> [Data]) throws -> Self {
        let replay = try RouteReplay(workspace: workspace, passport: passport,
                                     mapping: mapping, request: request, usePlan: usePlan)
        return try replay.verify(observations())
    }
}

struct RouteReplay {
    let operation: DecisionOperation
    let requestDigest: String
    let plan: SelectionPlan
    let roles: [String: PassportBinding]
    let use: (plan: DecisionUsePlan, digest: String, delivery: DecisionDelivery)?

    init(workspace: URL, passport: Data, mapping: Data, request: Data, usePlan: Data?, reporting: Bool = false) throws {
        let operation = try DecisionOperation(workspace: workspace, passport: passport,
                                              mapping: mapping, request: request)
        self.operation = operation
        requestDigest = Catalog.sha256(request)
        // DecisionOperation already checked the original request for duplicate keys.
        struct Request: Decodable {
            let selectionPlan: SelectionPlan?
            let usePlanDigest: String?
        }
        let config = try JSONDecoder().decode(Request.self, from: request)
        guard let plan = config.selectionPlan else {
            throw Catalog.Problem("Expected selectionPlan from the operation configuration")
        }
        self.plan = plan
        if let usePlan {
            guard let delivery = operation.delivery else {
                throw Catalog.Problem("Expected delivery for observed_use")
            }
            let site = operation.catalog.sites[0]
            let resolved = try DecisionUsePlan.read(usePlan, digest: config.usePlanDigest,
                passportDigest: operation.catalog.passport.digest, binding: site.binding, criterion: site.criteria[0])
            use = (resolved, Catalog.sha256(usePlan), delivery)
        } else {
            guard config.usePlanDigest == nil else {
                throw Catalog.Problem("This request requires --verify-use and a pinned consumer plan")
            }
            use = nil
        }
        roles = try plan.resolve(in: operation.catalog, passport: passport, use: use?.plan, reporting: reporting)
    }

    func verify(_ observations: [Data]) throws -> SelectionUse {
        let events = try operation.read(observations)
        let start = plan.attempts.count + 1
        let trace = try DecisionTrace(events, count: start + (use == nil ? 1 : 2))
        let attempts = try readAttempts(trace)
        let first = attempts.first { $0.outcome == "route" }
        let rule, output: DecisionTrace.Entry
        let observed: SelectionUse.Use?
        if let use {
            let chain = try trace.use(use.plan, startingAt: start, links: SelectionPlan.links)
            rule = chain.decision
            output = chain.output
            let chosen = try value(rule, first: first)
            let received = try value(chain.input, first: first)
            observed = .init(profile: use.plan.profile, scope: use.plan.scope, planDigest: use.digest,
                             delivery: use.delivery,
                             decisionValue: chosen, consumerInput: received,
                             decisionEventID: rule.identity.eventID, consumerEventID: chain.input.identity.eventID)
        } else {
            rule = try entry(trace, start, element: operation.catalog.sites[0].element)
            output = try entry(trace, start + 1, element: plan.finalElement)
            observed = nil
        }
        try rule.observed.require("ordered_candidate_references", equals: attempts.map(\.reference).joined(separator: ";"))
        try rule.observed.require("rule_match", equals: first == nil ? "no_match" : "matched")
        try rule.observed.require("selection_decision", equals: first == nil ? "no_route" : "first_available")
        let decision = try operation.decision(in: events)
        let final = try value(output, first: first)
        return SelectionUse(requestDigest: requestDigest, attempts: attempts,
                            decision: decision, final: final, use: observed)
    }

    private func entry(_ trace: DecisionTrace, _ position: Int, element: String) throws -> DecisionTrace.Entry {
        guard let role = roles[element] else { throw Catalog.Problem("Unbound element \(element)") }
        return try trace.event(position, element: element, probe: role.probe)
    }

    func checkSource(_ entry: DecisionTrace.Entry) throws {
        let element = entry.identity.element
        guard let role = roles[element] else { throw Catalog.Problem("Unbound element \(element)") }
        try entry.observed.checkSource(contract: role.contract, anchor: role.anchor)
    }

    private func readAttempts(_ trace: DecisionTrace) throws -> [SelectionUse.Attempt] {
        try plan.attempts.enumerated().map { index, planned in
            let item = try entry(trace, index + 1, element: planned.element)
            try checkSource(item)
            let event = item.observed
            try event.require("invocation_order", equals: String(index))
            try event.require("component_id", equals: planned.component)
            let outcome = try event.required("candidate_outcome")
            guard outcome == "route" || outcome == "no_path" else {
                throw Catalog.Problem("Unknown candidate_outcome for attempt \(index)")
            }
            return .init(event: item.identity, component: planned.component, outcome: outcome,
                         reference: "candidate:\(index):\(outcome)")
        }
    }

    private func value(_ entry: DecisionTrace.Entry, first: SelectionUse.Attempt?) throws -> SelectionUse.Value {
        try checkSource(entry)
        let output = entry.observed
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
        return .init(event: entry.identity, kind: kind, selectedReference: fields["selected_candidate_reference"],
                     selectedComponent: fields["selected_component_id"], selectedElement: fields["selected_element_id"])
    }
}
