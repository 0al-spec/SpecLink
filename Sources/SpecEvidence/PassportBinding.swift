import CatalogModel
import FeaturePassport
import Foundation

/// A projection of the fields used by this profile. FeaturePassport owns validation.
struct PassportBinding {
    struct Use: Decodable {
        let element_id, relation: String
        let invocation_order: Int?
    }

    let passport: Catalog.Passport
    let contract: Catalog.Contract
    let nodeFile, binding: String
    let probeDeclaration: DecisionUsePlan.Probe
    let requiredProbe: Bool
    var probe: String { probeDeclaration.id }
    let anchor: Catalog.Anchor
    let role: String
    let uses: [Use]

    init(_ bytes: Data, element: String, criterion: String) throws {
        try CheckedJSON.validateUniqueMembers(bytes)
        let issues = try PassportValidator().validate(bytes)
        if let problem = issues.first {
            throw Catalog.Problem("passport.\(problem.code): \(problem.message)")
        }
        let document = try JSONDecoder().decode(PassportDocument.self, from: bytes)
        let spec = document.spec
        let declaration = try one(spec.implementation.elements.filter { $0.id == element },
                                  "implementation element \(element)")
        role = declaration.role
        uses = declaration.uses ?? []
        anchor = try one(declaration.anchors.filter { $0.language == "swift" },
                         "Swift source anchor for element \(element)")
        let match = try one(spec.implementation.bindings.filter {
            $0.element_ids.contains(element) && $0.acceptance_criteria_ids.contains(criterion)
        }, "binding for element \(element) and criterion \(criterion)")
        let contractIDs = match.contract_ref_ids ?? []
        let reference = try one((spec.contract_refs ?? []).filter {
            contractIDs.contains($0.id) && $0.provider == "specgraph" && $0.relation == "implements"
        }, "specgraph contract for binding \(match.id)")
        let observation = try one(spec.evidence.probes.filter {
            $0.event == "fp.feature.code_path.executed" && $0.element_ids?.contains(element) == true
        }, "code-path probe for element \(element)")

        let locator = try PassportDocument.locator(for: reference.id, in: bytes)
        guard let workspace = locator.workspace, let node = locator.node_id,
              let scenario = locator.scenario_id, let revision = locator.spec_sha256,
              let file = locator.node_file, locator.review_state == "reviewed" else {
            throw Catalog.Problem("contract.locator requires a reviewed, revision-pinned scenario")
        }
        guard node.range(of: #"^[A-Z][A-Z0-9_-]*-SPEC-[0-9]{4,}$"#, options: .regularExpression) != nil,
              file == "specs/nodes/\(node).yaml" || file == ".specgraph-workspace/specs/nodes/\(node).yaml" else {
            throw Catalog.Problem("contract.node_file does not match the node ID")
        }
        nodeFile = "specs/nodes/\(node).yaml"
        contract = .init(reference: reference.id, workspace: workspace, node: node,
                         scenario: scenario, revision: revision)
        let metadata = document.metadata
        passport = .init(id: metadata.passport_id, feature: metadata.feature_id,
                         version: metadata.version, digest: Catalog.sha256(bytes))
        binding = match.id
        requiredProbe = observation.required == true && observation.element_ids == [element]
        probeDeclaration = .init(id: observation.id,
                                 requiredRuntimeFields: Set(observation.required_runtime_fields ?? []),
                                 allowedAttributes: Set(observation.attributes ?? []),
                                 consumes: uses.filter { $0.relation == "consumes" }.map(\.element_id))
    }

    func check(_ catalog: Catalog) throws {
        guard catalog.passport == passport else { throw Catalog.Problem("passport identity or digest mismatch") }
        try checkContract(catalog.contract, contract)
        guard catalog.sites[0].binding == binding else { throw Catalog.Problem("site.binding mismatch") }
        guard catalog.sites[0].anchor == anchor else { throw Catalog.Problem("site.anchor mismatch") }
        guard catalog.sites[0].probe == probe else { throw Catalog.Problem("site.probe mismatch") }
    }
}

func checkContract(_ actual: Catalog.Contract?, _ expected: Catalog.Contract?) throws {
    if actual == nil && expected == nil { return }
    guard let actual, let expected else { throw Catalog.Problem("contract scope mismatch") }
    guard actual.workspace == expected.workspace else { throw Catalog.Problem("contract.workspace mismatch") }
    guard actual.node == expected.node else { throw Catalog.Problem("contract.node mismatch") }
    guard actual.scenario == expected.scenario else { throw Catalog.Problem("contract.scenario mismatch") }
    guard actual.revision == expected.revision else { throw Catalog.Problem("contract.revision mismatch") }
    guard actual == expected else { throw Catalog.Problem("contract reference mismatch") }
}

private func one<T>(_ items: [T], _ field: String) throws -> T {
    guard items.count == 1 else { throw Catalog.Problem("Expected one \(field), found \(items.count)") }
    return items[0]
}

struct PassportDocument: Decodable {
    struct Metadata: Decodable { let passport_id, feature_id, version: String }
    struct Locator: Decodable {
        let workspace, node_id, scenario_id, spec_sha256, node_file, review_state: String?
    }
    struct Reference: Decodable {
        let id, relation, provider: String
    }
    struct Binding: Decodable {
        let id: String
        let contract_ref_ids: [String]?
        let element_ids, acceptance_criteria_ids: [String]
    }
    struct Probe: Decodable {
        let id, event: String
        let required: Bool?
        let required_when: String?
        let element_ids, required_runtime_fields, attributes: [String]?
    }
    struct Element: Decodable {
        let id, role: String
        let anchors: [Catalog.Anchor]
        let uses: [PassportBinding.Use]?
    }
    struct Implementation: Decodable {
        let elements: [Element]
        let bindings: [Binding]
    }
    struct Evidence: Decodable { let probes: [Probe] }
    struct Spec: Decodable {
        let contract_refs: [Reference]?
        let implementation: Implementation
        let evidence: Evidence
    }
    let metadata: Metadata
    let spec: Spec

    // Other providers own their opaque locator formats. Interpret only the
    // selected SpecGraph locator, after the passport's IDs have been validated.
    static func locator(for id: String, in bytes: Data) throws -> Locator {
        guard let root = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let spec = root["spec"] as? [String: Any],
              let references = spec["contract_refs"] as? [[String: Any]] else {
            throw Catalog.Problem("Missing passport contract references")
        }
        let reference = try one(references.filter { $0["id"] as? String == id }, "contract reference \(id)")
        guard let locator = reference["locator"] as? [String: Any] else {
            throw Catalog.Problem("Missing locator for contract reference \(id)")
        }
        guard locator["mapping_sha256"] == nil, locator["pointers"] == nil else {
            throw Catalog.Problem("Trial locator fields require the explicit specgraph_trial mode")
        }
        return try JSONDecoder().decode(Locator.self, from: JSONSerialization.data(withJSONObject: locator))
    }
}
