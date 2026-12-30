import CatalogModel
import Foundation

extension CatalogProjection {
    /// Local bindings are explicit. No workspace or external contract is
    /// inferred from the spelling of a criterion.
    public static func local(passport: Data, plan: Data, mapping: Data) throws -> Data {
        let names = try CheckedJSON.decode(Catalog.Mapping.self, from: mapping)
        try ClientMapping.checkScope(mapping)
        let owner = try Catalog.validateFlowBinding(mapping)
        let selection = try CheckedJSON.decode(ClientMapping.self, from: mapping).client
        let config = try selection.resolve(names: names, passport: passport, plan: plan, owner: owner)
        let selected = config.plan
        func role(_ item: DecisionUsePlan.Role, _ field: String) throws -> Catalog.ClientBinding.Role {
            guard let anchor = config.anchors[item.element_id] else { throw Catalog.Problem("Missing role anchor") }
            return .init(element: item.element_id, probe: item.probe_id, field: field, anchor: anchor)
        }
        let client = try Catalog.ClientBinding(profile: selection.profile, planDigest: selection.planDigest,
            mappingDigest: Catalog.sha256(mapping), testModule: selection.testModule,
            decision: role(selected.decision, selection.decision.field),
            consumer: role(selected.consumer, selection.consumer.field),
            output: role(selected.output, selection.output.field),
            owner: Catalog.owner(mapping: mapping, anchors: config.anchors))
        return try Catalog.snapshot(mapping: names, contract: nil, passport: config.passport,
                                    binding: selected.binding_id, probe: client.decision.probe,
                                    anchor: client.decision.anchor, requires: selection.requires, client: client)
    }
}

private struct ClientMapping: Decodable {
    static func checkScope(_ data: Data) throws {
        let allowed = Set(["namespace", "element", "criterion", "site", "obligations", "ports", "client"])
        let fields = Set(["binding", "profile", "planDigest", "testModule", "revision", "inputLink",
                          "outputLink", "decision", "consumer", "output", "requires"])
        guard let raw = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(raw.keys) == allowed, let selection = raw["client"] as? [String: Any],
              [fields, fields.union(["bind"])].contains(Set(selection.keys)) else {
            throw Catalog.Problem("Expected only local mapping fields")
        }
    }

    struct Field: Decodable { let element, field: String }
    struct Selection: Decodable {
        let binding, profile, planDigest, testModule, revision: String
        let inputLink, outputLink: String
        let decision, consumer, output: Field
        let requires: [String]

        func resolve(names: Catalog.Mapping, passport: Data, plan: Data, owner: String?) throws -> LocalUsePlan {
            let reserved = ["trace_sequence", inputLink, outputLink]
            let chosen = [decision, consumer, output]
            guard names.element == decision.element, Set(reserved).count == 3,
                  !reserved.contains(""), chosen.allSatisfy({ !reserved.contains($0.field) }),
                  Set(names.ports.map(\.capability)) == Set(requires) else {
                throw Catalog.Problem("Expected distinct value fields and exactly the selected capabilities")
            }
            let resolved = try LocalUsePlan(passport: passport, plan: plan, digest: planDigest,
                binding: binding, criterion: names.criterion, revision: revision,
                roles: chosen.map { .init(element: $0.element, fields: [$0.field]) },
                links: .init(input: inputLink, output: outputLink), owner: owner)
            guard resolved.plan.profile == profile else { throw Catalog.Problem("Client profile mismatch") }
            return resolved
        }
    }

    let client: Selection
}
