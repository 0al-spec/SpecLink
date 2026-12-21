import CatalogModel
import Foundation
import SpecEvidence
import SwiftParser

enum ClientCommand: String {
    case capture = "--client-snapshot"
    case report = "--client-report"

    func run(_ arguments: [String], encoder: JSONEncoder) throws {
        guard arguments.count == (self == .capture ? 5 : 7) else {
            throw Catalog.Problem("Expected ROOT PACKAGE_DESCRIPTION CATALOG [SNAPSHOT XUNIT]")
        }
        func read(_ index: Int) throws -> Data { try Data(contentsOf: URL(fileURLWithPath: arguments[index])) }
        let root = URL(fileURLWithPath: arguments[2]).standardizedFileURL.resolvingSymlinksInPath()
        let catalog = try Catalog.read(read(4))
        let snapshot = try ClientSnapshot(root: root, description: read(3), catalog: catalog)
        let bytes = try encoder.encode(snapshot) + Data([10])
        switch self {
        case .capture:
            FileHandle.standardOutput.write(bytes)
        case .report:
            guard try read(5) == bytes else { throw Catalog.Problem("Client source or binding changed during testing") }
            let report = try ClientTestReport(catalog: catalog, links: snapshot.links,
                                              sourceDigest: Catalog.sha256(bytes), xunit: read(6))
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
        }
    }
}

/// A local before/after check. The launcher supplies the fresh SwiftPM
/// description and xUnit file for this attempt.
private struct ClientSnapshot: Encodable {
    let schemaVersion = 1
    let catalogDigest, packageDigest: String
    let sources: [String: String]
    let links: [Link]

    init(root: URL, description: Data, catalog: Catalog) throws {
        guard let client = catalog.client else { throw Catalog.Problem("Expected a client catalog") }
        let members = try PackageSources.client(description, catalog: catalog, repository: root)
        func declared(_ path: String) throws -> Data {
            let file = try RepositoryPath.relative(path, to: root)
            guard file == path else { throw Catalog.Problem("Aliased client declaration") }
            return try Data(contentsOf: root.appendingPathComponent(file))
        }
        let projection = try CatalogProjection.local(passport: declared("passport.json"),
            plan: declared("plan.json"), mapping: declared("mapping.json"))
        guard Catalog.sha256(projection) == catalog.digest else { throw Catalog.Problem("Stale local binding") }
        var sources: [String: String] = [:]
        var links: [Link] = []
        var declarations: [String: [String]] = [:]
        for path in ["Package.swift", "Catalog.json"] {
            sources[path] = Catalog.sha256(try declared(path))
        }
        guard sources["Catalog.json"] == catalog.digest else { throw Catalog.Problem("Different build catalog") }
        for member in members {
            let bytes = try Data(contentsOf: root.appendingPathComponent(member.path))
            sources[member.path] = Catalog.sha256(bytes)
            guard let text = String(data: bytes, encoding: .utf8) else { throw Catalog.Problem("Invalid UTF-8 source") }
            let tree = Parser.parse(source: text)
            guard !tree.hasError else { throw Catalog.Problem("Syntax error in \(member.path)") }
            let index = Index(catalog: catalog, file: member.path, tree: tree)
            index.walk(tree)
            guard index.problems.isEmpty,
                  index.links.allSatisfy({ ($0.kind == "verifies") == member.isTest }) else {
                throw Catalog.Problem("Invalid declaration or target for a link in \(member.path)")
            }
            links += index.links
            if !member.isTest {
                for name in index.topLevelFunctions { declarations[name, default: []].append(member.path) }
            }
        }
        try validateSourceLinks(links, catalog: catalog)
        guard links.filter({ $0.kind == "scope" || $0.kind == "implements" }).count == 1 else {
            throw Catalog.Problem("Expected one linked decision site")
        }
        for role in [client.consumer, client.output] {
            guard declarations[role.anchor.symbol] == [role.anchor.path] else {
                throw Catalog.Problem("Missing or ambiguous declaration for \(role.element)")
            }
        }
        self.links = links
        self.sources = sources
        catalogDigest = catalog.digest
        packageDigest = Catalog.sha256(description)
    }
}
