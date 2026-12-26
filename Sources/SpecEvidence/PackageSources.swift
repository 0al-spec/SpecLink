import CatalogModel
import Foundation

/// SwiftPM's source list is the authority for all authored Swift files in the
/// selected implementation, executable and test targets.
public enum PackageSources {
    public static func routeFixture(_ bytes: Data, repository: URL) throws -> [String] {
        try sources(bytes, repository: repository, names: ["RouteExample", "RouteDemo", "RouteTests"], test: nil, host: true)
            .map(\.path)
    }

    package static func routeContracts(_ bytes: Data, repository: URL) throws -> [Member] {
        try sources(bytes, repository: repository, names: ["RouteContracts", "RouteContractTests"],
                    test: "RouteContractTests", host: true)
    }

    public struct Member: Codable, Sendable {
        public let module, path: String
        public let isTest: Bool
    }

    public static func client(_ bytes: Data, catalog: Catalog, repository: URL) throws -> [Member] {
        guard let client = catalog.client else { throw Catalog.Problem("Expected a local catalog") }
        let app = client.decision.anchor.module
        let members = try sources(bytes, repository: repository, names: [app, client.testModule], test: client.testModule)
        for role in client.roles {
            guard members.contains(where: { $0.module == app && $0.path == role.anchor.path }) else {
                throw Catalog.Problem("The selected Swift target does not contain \(role.anchor.path)")
            }
        }
        return members
    }

    private static func sources(_ bytes: Data, repository: URL, names: [String], test: String?,
                                host: Bool = false) throws -> [Member] {
        let description = try CheckedJSON.decode(Description.self, from: bytes)
        let root = repository.standardizedFileURL.resolvingSymlinksInPath()
        let package = URL(fileURLWithPath: description.path).standardizedFileURL.resolvingSymlinksInPath()
        // Only the repository fixtures can use the separate Host manifest.
        let hostPackage = host && package.path == root.appendingPathComponent("Host").path
        guard description.path.hasPrefix("/"), package.path == root.path || hostPackage else {
            throw Catalog.Problem("SwiftPM description is for another repository")
        }
        var files: [Member] = []
        for name in names {
            let matches = description.targets.filter { $0.name == name }
            guard matches.count == 1, let target = matches.first, target.module_type == "SwiftTarget",
                  RepositoryPath.isCanonical(target.path), !target.sources.isEmpty else {
                throw Catalog.Problem("Expected one SwiftPM target with sources: \(name)")
            }
            if let test {
                guard target.c99name == name,
                      name == test ? target.type == "test" : ["executable", "library"].contains(target.type ?? "") else {
                    throw Catalog.Problem("Unexpected SwiftPM module or target type for \(name)")
                }
            }
            for source in target.sources.sorted() {
                guard RepositoryPath.isCanonical(source), source.hasSuffix(".swift") else {
                    throw Catalog.Problem("Invalid SwiftPM source in \(name): \(source)")
                }
                let relative = target.path + "/" + source
                let path = try RepositoryPath.relative(package.appendingPathComponent(relative).path, to: root)
                guard path == relative else {
                    throw Catalog.Problem("Aliased or misplaced package source in \(name)")
                }
                files.append(Member(module: name, path: path, isTest: name == test))
            }
        }
        guard Set(files.map(\.path)).count == files.count else { throw Catalog.Problem("Duplicate SwiftPM source paths") }
        return files
    }

    private struct Description: Decodable {
        struct Target: Decodable {
            let name, module_type, path: String
            let sources: [String]
            let type, c99name: String?
        }
        let path: String
        let targets: [Target]
    }
}
