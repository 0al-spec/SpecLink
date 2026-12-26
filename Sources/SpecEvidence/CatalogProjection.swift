import CatalogModel
import FeaturePassport
import Foundation
import Yams

/// An explicit refresh reads external sources. Ordinary plugin builds read the snapshot only.
public enum CatalogProjection {
    public static func generate(workspace: URL, passport: Data, mapping: Data) throws -> Data {
        try project(workspace: workspace, passport: passport, mapping: mapping, native: nil)
    }

    package struct NativeInput {
        let declaration: Data
        let validate: (URL, Catalog.Contract) throws -> Void

        package init(declaration: Data, validate: @escaping (URL, Catalog.Contract) throws -> Void) {
            self.declaration = declaration
            self.validate = validate
        }
    }

    package static func project(workspace: URL, passport: Data, mapping: Data, native: NativeInput?) throws -> Data {
        let names = try CheckedJSON.decode(Catalog.Mapping.self, from: mapping)
        var allowed: Set<String> = ["namespace", "element", "criterion", "site", "obligations", "ports"]
        if native != nil { allowed.insert("native") }
        guard let fields = try JSONSerialization.jsonObject(with: mapping) as? [String: Any],
              Set(fields.keys) == allowed else {
            throw Catalog.Problem("Expected a mapping for the selected catalog mode")
        }
        if let nativeFields = fields["native"] {
            guard let pin = nativeFields as? [String: Any], Set(pin.keys) == ["profile", "capabilitiesDigest"] else {
                throw Catalog.Problem("Expected an explicit native profile and capabilities digest")
            }
        }
        let source = try PassportBinding(passport, element: names.element, criterion: names.criterion)
        let (path, raw) = try readNode(workspace, file: source.nodeFile, contract: source.contract)
        let declared = try native.map { reader in
            let requires = try NativePorts.resolve(reader.declaration, names: names, source: source)
            try reader.validate(path, source.contract)
            return requires
        }
        let node = try YAMLDecoder().decode(NodeDocument.self, from: raw)
        let scenario = try node.scenario(source.contract, status: "reviewed")
        if declared != nil {
            guard node.specification.bdd_scenarios.allSatisfy({ $0.requires == nil }) else {
                throw Catalog.Problem("Native scenarios cannot declare inline requires")
            }
        }
        return try Catalog.snapshot(mapping: names, contract: source.contract, passport: source.passport,
                                    binding: source.binding, probe: source.probe,
                                    anchor: source.anchor, requires: declared ?? scenario.requires ?? [])
    }

    private static func readNode(_ workspace: URL, file: String, contract: Catalog.Contract) throws -> (URL, Data) {
        let root = workspace.standardizedFileURL.resolvingSymlinksInPath()
        func read(_ relative: String) throws -> Data {
            let file = root.appendingPathComponent(relative)
            guard file.standardizedFileURL.resolvingSymlinksInPath().path == file.path else {
                throw Catalog.Problem("Unexpected workspace path: \(relative)")
            }
            return try Data(contentsOf: file)
        }
        let project = try YAMLDecoder().decode(Project.self, from: read("specgraph.project.yaml"))
        guard project.artifact_kind == "specgraph_project_config", project.schema_version == 1,
              project.project_id == contract.workspace, project.workspace.specs_root == "specs/" else {
            throw Catalog.Problem("contract.workspace mismatch")
        }
        let raw = try read(file)
        guard Catalog.sha256(raw) == contract.revision else {
            throw Catalog.Problem("contract.revision mismatch for \(file)")
        }
        return (root.appendingPathComponent(file), raw)
    }

    /// A draft projects all acceptance items in declaration order without creating a reviewed contract.
    public static func trial(workspace: URL, passport: Data, mapping: Data,
                             validate: ((URL, Catalog.Trial) throws -> Void)? = nil) throws -> Data {
        let names = try CheckedJSON.decode(Catalog.TrialMapping.self, from: mapping)
        // Decodable drops unknown fields. Mixed profiles or partially understood pins must fail.
        let regenerated = try JSONEncoder().encode(names)
        guard let fields = try JSONSerialization.jsonObject(with: mapping) as? NSDictionary,
              fields.isEqual(try JSONSerialization.jsonObject(with: regenerated)) else {
            throw Catalog.Problem("Expected only specgraph trial mapping fields")
        }
        let source = try TrialSource(passport, element: names.element, mappingDigest: Catalog.sha256(mapping))
        let (path, raw) = try readNode(workspace, file: source.file, contract: source.pin)
        let node = try YAMLDecoder().decode(NodeDocument.self, from: raw)
        _ = try node.scenario(source.pin, status: source.state.rawValue)
        struct Boundary: Decodable {
            let gate_state: String
            let acceptance: [String]
        }
        let boundary = try YAMLDecoder().decode(Boundary.self, from: raw)
        guard boundary.gate_state == "none", boundary.acceptance == source.criteria.map(\.text),
              source.pointers == names.pointers, names.pointers.map(\.id) == source.criteria.map(\.id),
              names.pointers.flatMap(\.scenarios).sorted() == node.specification.bdd_scenarios.map(\.id).sorted(),
              node.specification.bdd_scenarios.allSatisfy({ $0.requires == nil }) else {
            throw Catalog.Problem("Expected an ungated trial with exact acceptance text and explicit local ports")
        }
        let trial = Catalog.Trial(source.pin, reviewState: source.state, profile: names.profile,
                                  mappingDigest: source.mappingDigest, pointers: names.pointers)
        try validate?(path, trial)
        return try Catalog.trialSnapshot(mapping: names, trial: trial, passport: source.passport,
                                         binding: source.binding, probe: source.probe,
                                         anchor: source.anchor, criteria: source.criteria.map(\.id))
    }

    /// Compare with an independently regenerated snapshot, including Swift-only mappings.
    public static func verify(_ bytes: Data, against expectedBytes: Data) throws {
        let actual = try Catalog.read(bytes)
        let expected = try Catalog.read(expectedBytes)
        try checkContract(actual.contract, expected.contract)
        guard actual.sites[0].binding == expected.sites[0].binding else {
            throw Catalog.Problem("site.binding mismatch")
        }
        guard actual.sites[0].anchor == expected.sites[0].anchor else {
            throw Catalog.Problem("site.anchor mismatch")
        }
        guard actual.passport == expected.passport else { throw Catalog.Problem("passport mismatch") }
        guard bytes == expectedBytes else { throw Catalog.Problem("catalog bytes differ from the projection") }
    }
}

private struct Project: Decodable {
    struct Paths: Decodable { let specs_root: String }
    let artifact_kind, project_id: String
    let schema_version: Int
    let workspace: Paths
}

/// This profile requires an unambiguous single-element draft. Reviewed PassportBinding stays strict.
private struct TrialSource {
    struct Criterion: Decodable { let id, text: String }
    struct Header: Decodable {
        struct Metadata: Decodable { let status: String }
        struct Intent: Decodable { let acceptance_criteria: [Criterion] }
        struct Locator: Codable {
            let workspace, node_id, node_file, scenario_id, review_state, spec_sha256, mapping_sha256: String
            let pointers: [Catalog.Trial.Pointer]
        }
        struct Reference: Decodable { let locator: Locator }
        struct Spec: Decodable {
            let intent: Intent
            let contract_refs: [Reference]
        }
        let metadata: Metadata
        let spec: Spec
    }
    let passport: Catalog.Passport
    let pin: Catalog.Contract
    let state: Catalog.Trial.ReviewState
    let file, binding, probe, mappingDigest: String
    let anchor: Catalog.Anchor
    let criteria: [Criterion]
    let pointers: [Catalog.Trial.Pointer]

    init(_ bytes: Data, element: String, mappingDigest: String) throws {
        try CheckedJSON.validateUniqueMembers(bytes)
        if let issue = try PassportValidator().validate(bytes).first {
            throw Catalog.Problem("passport.\(issue.code): \(issue.message)")
        }
        let header = try JSONDecoder().decode(Header.self, from: bytes)
        let document = try JSONDecoder().decode(PassportDocument.self, from: bytes)
        let spec = document.spec
        let implementation = spec.implementation
        criteria = header.spec.intent.acceptance_criteria
        guard header.metadata.status == "draft", implementation.elements.count == 1,
              let subject = implementation.elements.first, subject.id == element,
              subject.anchors.count == 1, let source = subject.anchors.first, source.language == "swift",
              implementation.bindings.count == 1, let match = implementation.bindings.first,
              match.element_ids == [element], match.acceptance_criteria_ids == criteria.map(\.id),
              let references = spec.contract_refs, references.count == 1, let reference = references.first,
              reference.provider == "specgraph", reference.relation == "implements",
              match.contract_ref_ids == [reference.id],
              spec.evidence.probes.count == 1, let entry = spec.evidence.probes.first,
              entry.event == "fp.feature.code_path.executed", entry.element_ids == [element] else {
            throw Catalog.Problem("Expected one draft trial binding for all declared criteria and one Swift anchor")
        }
        let locator = header.spec.contract_refs[0].locator
        let node = locator.node_id
        guard let root = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let fields = root["spec"] as? [String: Any],
              let refs = fields["contract_refs"] as? [[String: Any]],
              let address = refs.first?["locator"] as? NSDictionary,
              address.isEqual(try JSONSerialization.jsonObject(with: JSONEncoder().encode(locator))),
              node.range(of: #"^[A-Z][A-Z0-9_-]*-SPEC-[0-9]{4,}$"#, options: .regularExpression) != nil,
              mappingDigest == locator.mapping_sha256,
              locator.node_file == "specs/nodes/\(node).yaml",
              let state = Catalog.Trial.ReviewState(rawValue: locator.review_state) else {
            throw Catalog.Problem("Trial locator requires an allowed node status and pinned spec and mapping")
        }
        self.state = state
        pointers = locator.pointers
        self.mappingDigest = mappingDigest
        let metadata = document.metadata
        passport = .init(id: metadata.passport_id, feature: metadata.feature_id,
                         version: metadata.version, digest: Catalog.sha256(bytes))
        pin = .init(reference: reference.id, workspace: locator.workspace, node: node,
                    scenario: locator.scenario_id, revision: locator.spec_sha256)
        file = locator.node_file
        binding = match.id
        probe = entry.id
        anchor = source
    }
}

private struct NodeDocument: Decodable {
    struct Scenario: Decodable {
        let id: String
        let requires: [String]?
    }
    struct Specification: Decodable { let bdd_scenarios: [Scenario] }
    let id, kind, status: String
    let specification: Specification

    func scenario(_ contract: Catalog.Contract, status expected: String) throws -> Scenario {
        guard kind == "spec", id == contract.node, status == expected else {
            throw Catalog.Problem("Expected the \(expected) spec \(contract.node)")
        }
        let matches = specification.bdd_scenarios.filter { $0.id == contract.scenario }
        guard matches.count == 1, let scenario = matches.first else {
            throw Catalog.Problem("contract.scenario \(contract.scenario) matched \(matches.count) nodes")
        }
        return scenario
    }
}

private struct NativePorts: Decodable {
    let version: Int
    let workspace, node, revision, scenario, binding, criterion, element: String
    let requires: [String]

    static func resolve(_ bytes: Data, names: Catalog.Mapping, source: PassportBinding) throws -> [String] {
        guard let pin = names.native, pin.profile == "bdd_scenarios_v1",
              pin.capabilitiesDigest == Catalog.sha256(bytes) else {
            throw Catalog.Problem("Expected bdd_scenarios_v1 and the pinned capabilities digest")
        }
        let ports = try CheckedJSON.decode(Self.self, from: bytes)
        let keys: Set<String> = ["version", "workspace", "node", "revision", "scenario",
                                 "binding", "criterion", "element", "requires"]
        guard let raw = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              Set(raw.keys) == keys, ports.version == 1,
              ports.workspace == source.contract.workspace, ports.node == source.contract.node,
              ports.revision == source.contract.revision, ports.scenario == source.contract.scenario,
              ports.binding == source.binding, ports.criterion == names.criterion,
              ports.element == names.element, Set(ports.requires) == Set(names.ports.map(\.capability)) else {
            throw Catalog.Problem("Expected capabilities for the selected scenario, revision, binding and ports")
        }
        return ports.requires
    }
}
