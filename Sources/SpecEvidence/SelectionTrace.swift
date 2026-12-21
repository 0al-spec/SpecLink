import CatalogModel
import Foundation

/// The plan comes from the caller. A shorter or reordered journal cannot redefine the attempts.
struct SelectionPlan: Decodable {
    static let links = DecisionUsePlan.Links(input: "decision_event_id", output: "consumer_event_id")

    struct Attempt: Decodable {
        let component, element: String
    }
    let attempts: [Attempt]
    let finalElement: String

    func resolve(in catalog: Catalog, passport: Data, use: DecisionUsePlan?, reporting: Bool) throws -> [String: PassportBinding] {
        let site = catalog.sites[0]
        let elements = Set(attempts.map(\.element))
        guard !attempts.isEmpty, attempts.allSatisfy({ present($0.component) && present($0.element) }),
              present(finalElement), finalElement != site.element,
              !elements.contains(site.element), !elements.contains(finalElement) else {
            throw Catalog.Problem("Expected planned attempts and distinct attempt, decision and final elements")
        }
        var required = elements.union([finalElement, site.element])
        if let use {
            guard (use.profile == "first_available_v1" || (reporting && present(use.profile))),
                  use.inputs.count == elements.count, Set(use.inputs.map(\.element_id)) == elements,
                  use.decision.element_id == site.element, use.output.element_id == finalElement,
                  required.insert(use.consumer.element_id).inserted else {
                throw Catalog.Problem("Expected planned route roles and a distinct consumer")
            }
        }
        var bindings: [String: PassportBinding] = [:]
        for element in required.sorted() {
            let source = try PassportBinding(passport, element: element, criterion: site.criteria[0])
            let anchor = source.anchor
            guard source.binding == site.binding, source.contract == catalog.contract,
                  source.role != "test",
                  anchor.repository == site.anchor.repository, anchor.revision == site.anchor.revision,
                  RepositoryPath.isCanonical(anchor.path), present(anchor.module), present(anchor.symbol),
                  element == site.element || source.probe != site.probe else {
                throw Catalog.Problem("Unexpected selection binding, source or probe for \(element)")
            }
            bindings[element] = source
        }
        try checkComposition(bindings[finalElement]?.uses ?? [], decision: site.element)
        if let use {
            try use.checkBindings(bindings.mapValues(\.probeDeclaration), links: Self.links)
            try checkAttributes(use, bindings)
        }
        return bindings
    }

    private func checkAttributes(_ use: DecisionUsePlan, _ bindings: [String: PassportBinding]) throws {
        let source = ["contract_ref_id", "spec_id", "spec_review_state", "scenario_id", "spec_digest",
                      "source_repository", "source_revision", "source_path", "source_symbol"]
        let selected = ["result_kind", "selected_candidate_reference", "selected_component_id", "selected_element_id"]
        for role in use.inputs + [use.decision, use.consumer, use.output] {
            let fields: [String]
            switch role.element_id {
            case use.decision.element_id:
                fields = selected + ["rule_id", "rule_match", "selection_decision", "ordered_candidate_references"]
            case use.consumer.element_id, use.output.element_id:
                fields = selected
            default:
                fields = ["invocation_order", "component_id", "candidate_outcome"]
            }
            let allowed = bindings[role.element_id]?.probeDeclaration.allowedAttributes ?? []
            if let missing = (source + fields).first(where: { !allowed.contains($0) }) {
                throw Catalog.Problem("Missing declaration of \(missing) for \(role.probe_id)")
            }
        }
    }

    private func checkComposition(_ uses: [PassportBinding.Use], decision: String) throws {
        let evaluated = uses.filter { $0.relation == "evaluates" }.map(\.element_id)
        guard evaluated == [decision] else {
            throw Catalog.Problem("Expected \(finalElement) to evaluate \(decision) exactly once")
        }
        var invoked = Set<Int>()
        for edge in uses where edge.relation == "invokes" {
            guard let order = edge.invocation_order, attempts.indices.contains(order),
                  invoked.insert(order).inserted, attempts[order].element == edge.element_id else {
                throw Catalog.Problem("Invalid invokes edge for \(edge.element_id) in \(finalElement)")
            }
        }
        guard invoked.count == attempts.count else {
            throw Catalog.Problem("The invokes edges of \(finalElement) do not cover the planned attempts")
        }
    }
}

private func present(_ value: String) -> Bool {
    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}
