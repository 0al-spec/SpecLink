import CatalogModel
import Foundation
import Yams

/// An explicit refresh reads external sources. Ordinary plugin builds read the snapshot only.
public enum CatalogProjection {
    public static func generate(workspace: URL, passport: Data, mapping: Data) throws -> Data {
        let names = try CheckedJSON.decode(Catalog.Mapping.self, from: mapping)
        if let raw = try JSONSerialization.jsonObject(with: mapping) as? [String: Any], raw["client"] != nil {
            throw Catalog.Problem("A local client mapping requires generate-local")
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
        let node = try YAMLDecoder().decode(NodeDocument.self, from: raw)
        guard node.kind == "spec", node.id == source.contract.node, node.status == "reviewed" else {
            throw Catalog.Problem("Expected the reviewed spec \(source.contract.node)")
        }
        let scenarios = node.specification.bdd_scenarios.filter { $0.id == source.contract.scenario }
        guard scenarios.count == 1 else {
            throw Catalog.Problem("contract.scenario \(source.contract.scenario) matched \(scenarios.count) nodes")
        }
        return try Catalog.snapshot(mapping: names, contract: source.contract, passport: source.passport,
                                    binding: source.binding, probe: source.probe,
                                    anchor: source.anchor, requires: scenarios[0].requires ?? [])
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
