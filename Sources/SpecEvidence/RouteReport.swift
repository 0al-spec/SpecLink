import CatalogModel
import Foundation

extension SelectionUse {
    /// The request, plan and passport are validated before opening observations.
    /// Conflicting envelope identities throw. Valid partial journals yield findings.
    public static func report(workspace: URL, passport: Data, mapping: Data, request: Data,
                              usePlan: Data, observations: () throws -> [Data]) throws -> UseReport {
        try UseVerifier.route(workspace: workspace, passport: passport, mapping: mapping,
                              request: request, usePlan: usePlan, observations: observations)
    }
}

extension UseVerifier {
    public static func route(workspace: URL, passport: Data, mapping: Data, request: Data,
                             usePlan: Data, observations: () throws -> [Data]) throws -> UseReport {
        let replay = try RouteReplay(workspace: workspace, passport: passport, mapping: mapping,
                                     request: request, usePlan: usePlan, reporting: true)
        guard let use = replay.use else { throw Catalog.Problem("Expected an observed use plan") }
        let operation = replay.operation
        guard replay.roles.values.allSatisfy(\.requiredProbe) else {
            throw Catalog.Problem("Expected a distinct required probe for each route role")
        }
        let sources = replay.roles.sorted { $0.key < $1.key }.map {
            UseSource(element: $0.key, language: $0.value.anchor.language)
        }
        let context = UseContext(plan: use.plan, planDigest: use.digest, requestDigest: replay.requestDigest,
                                 passport: operation.catalog.passport, operationID: operation.operationID,
                                 artifactDigest: operation.artifactDigest, revision: operation.catalog.sites[0].anchor.revision,
                                 delivery: use.delivery, contract: operation.catalog.contract, sources: sources)
        let attempts = try replay.plan.attempts.map { attempt in
            guard let role = use.plan.inputs.first(where: { $0.element_id == attempt.element }) else {
                throw Catalog.Problem("Unbound route attempt")
            }
            return role
        }
        let profile = RouteComparison(plan: replay.plan, ruleID: operation.ruleID)
        return try Self.replay(context: context, profile: "first_available_v1", passport: passport,
                               plan: use.plan, attempts: attempts, links: SelectionPlan.links,
                               validate: replay.checkSource, observations: observations) {
            profile.assess($0, context: context)
        }
    }
}

private struct RouteComparison {
    let plan: SelectionPlan
    let ruleID: String

    func assess(_ journal: UseJournal, context: UseContext) -> UseReport {
        var issues: [UseFinding] = []
        var matches: [UseMatch] = []
        func collect(_ check: UseComparison) {
            issues += check.findings
            matches += check.matches
        }
        var outcomes: [String?] = []
        for (index, item) in journal.attempts.enumerated() {
            guard let item else { outcomes.append(nil); continue }
            var check = UseComparison(item, .attempt)
            check.check("invocation_order", String(index), showing: plan.attempts.indices.map(String.init))
            check.check("component_id", plan.attempts[index].component, showing: plan.attempts.map(\.component))
            let outcome = check.read("candidate_outcome", allowed: ["route", "no_path"])
            outcomes.append(check.findings.isEmpty ? outcome : nil)
            collect(check)
        }

        // An unknown attempt before the first match invalidates the choice.
        // A later gap cannot change an already established first match.
        let first = outcomes.firstIndex(of: "route")
        let known = !outcomes.prefix(first ?? outcomes.count).contains(nil)
        if let event = journal.decision {
            var check = UseComparison(event, .decision)
            check.check("rule_id", ruleID)
            if !outcomes.contains(nil) {
                let references = outcomes.enumerated().compactMap { index, outcome in
                    outcome.map { "candidate:\(index):\($0)" }
                }
                check.check("ordered_candidate_references", references.joined(separator: ";"))
            }
            if known {
                check.check("rule_match", first == nil ? "no_match" : "matched", showing: ["no_match", "matched"])
                check.check("selection_decision", first == nil ? "no_route" : "first_available",
                            showing: ["no_route", "first_available"])
            }
            collect(check)
        }
        if known {
            for (entry, boundary) in [(journal.decision, UseBoundary.decision),
                                      (journal.input, .consumerInput), (journal.output, .output)] {
                guard let entry else { continue }
                var check = UseComparison(entry, boundary)
                compare(&check, first: first)
                collect(check)
            }
        }
        return journal.report(context, adding: issues, matches: matches)
    }

    private func compare(_ check: inout UseComparison, first: Int?) {
        check.check("result_kind", first == nil ? "no_path" : "route", showing: ["no_path", "route"])
        if let first {
            let chosen = plan.attempts[first]
            check.check("selected_candidate_reference", "candidate:\(first):route",
                        showing: plan.attempts.indices.map { "candidate:\($0):route" })
            check.check("selected_component_id", chosen.component, showing: plan.attempts.map(\.component))
            check.check("selected_element_id", chosen.element, showing: plan.attempts.map(\.element))
        } else if check.attributes.keys.contains(where: { $0.hasPrefix("selected_") }) {
            check.record(.invalidValue, "selected_fields")
        }
    }
}
