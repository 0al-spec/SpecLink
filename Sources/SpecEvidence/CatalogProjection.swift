import CatalogModel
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
              project.project_id == source.contract.workspace, project.workspace.specs_root == "specs/" else {
            throw Catalog.Problem("contract.workspace mismatch")
        }
        let raw = try read(source.nodeFile)
        guard Catalog.sha256(raw) == source.contract.revision else {
            throw Catalog.Problem("contract.revision mismatch for \(source.nodeFile)")
        }
        let declared = try native.map { reader in
            let requires = try NativePorts.resolve(reader.declaration, names: names, source: source)
            try reader.validate(root.appendingPathComponent(source.nodeFile), source.contract)
            return requires
        }
        let node = try YAMLDecoder().decode(NodeDocument.self, from: raw)
        guard node.kind == "spec", node.id == source.contract.node, node.status == "reviewed" else {
            throw Catalog.Problem("Expected the reviewed spec \(source.contract.node)")
        }
        let scenarios = node.specification.bdd_scenarios.filter { $0.id == source.contract.scenario }
        guard scenarios.count == 1 else {
            throw Catalog.Problem("contract.scenario \(source.contract.scenario) matched \(scenarios.count) nodes")
        }
        if declared != nil {
            guard node.specification.bdd_scenarios.allSatisfy({ $0.requires == nil }) else {
                throw Catalog.Problem("Native scenarios cannot declare inline requires")
            }
        }
        return try Catalog.snapshot(mapping: names, contract: source.contract, passport: source.passport,
                                    binding: source.binding, probe: source.probe,
                                    anchor: source.anchor, requires: declared ?? scenarios[0].requires ?? [])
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

private struct NodeDocument: Decodable {
    struct Scenario: Decodable {
        let id: String
        let requires: [String]?
    }
    struct Specification: Decodable { let bdd_scenarios: [Scenario] }
    let id, kind, status: String
    let specification: Specification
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
