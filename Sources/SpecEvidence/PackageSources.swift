import CatalogModel
import Foundation

/// SwiftPM's source list is the authority for all authored Swift files in the
/// demonstration's implementation, executable and test targets.
public enum PackageSources {
    public static func routeFixture(_ bytes: Data, repository: URL) throws -> [String] {
        let description = try CheckedJSON.decode(Description.self, from: bytes)
        let root = repository.standardizedFileURL.resolvingSymlinksInPath()
        guard description.path.hasPrefix("/"),
              URL(fileURLWithPath: description.path).standardizedFileURL.resolvingSymlinksInPath().path == root.path else {
            throw Catalog.Problem("SwiftPM description is for another repository")
        }
        var files: [String] = []
        for name in ["RouteExample", "RouteDemo", "RouteTests"] {
            let matches = description.targets.filter { $0.name == name }
            guard matches.count == 1, let target = matches.first, target.module_type == "SwiftTarget",
                  RepositoryPath.isCanonical(target.path), !target.sources.isEmpty else {
                throw Catalog.Problem("Expected one SwiftPM target with sources: \(name)")
            }
            for source in target.sources.sorted() {
                guard RepositoryPath.isCanonical(source), source.hasSuffix(".swift") else {
                    throw Catalog.Problem("Invalid SwiftPM source in \(name): \(source)")
                }
                files.append(try RepositoryPath.relative(target.path + "/" + source, to: root))
            }
        }
        guard Set(files).count == files.count else { throw Catalog.Problem("Duplicate SwiftPM source paths") }
        return files
    }

    private struct Description: Decodable {
        struct Target: Decodable {
            let name, module_type, path: String
            let sources: [String]
        }
        let path: String
        let targets: [Target]
    }
}
