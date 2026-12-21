import CatalogModel
import Foundation
import SpecEvidence
import Testing

@Test
func repositoryPathsUseCanonicalCoordinatesAndRejectEscapes() throws {
    let manager = FileManager.default
    let base = ProcessInfo.processInfo.environment["TMPDIR"].map { URL(fileURLWithPath: $0) }
        ?? manager.temporaryDirectory
    let directory = base.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let repository = directory.appendingPathComponent("repository", isDirectory: true)
    try manager.createDirectory(at: repository, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: directory) }
    let file = repository.appendingPathComponent("Example.swift")
    let outside = directory.appendingPathComponent("Outside.swift")
    try Data().write(to: file)
    try Data().write(to: outside)
    try manager.createSymbolicLink(at: repository.appendingPathComponent("Alias.swift"), withDestinationURL: outside)

    #expect(try RepositoryPath.relative("./Example.swift", to: repository) == "Example.swift")
    #expect(try RepositoryPath.relative(file.path, to: repository) == "Example.swift")
    #expect(throws: Catalog.Problem.self) { try RepositoryPath.relative("../Outside.swift", to: repository) }
    #expect(throws: Catalog.Problem.self) { try RepositoryPath.relative("Alias.swift", to: repository) }
}

@Test
func swiftPMListsEveryAuthoredSourceInTheSelectedTargets() throws {
    let repository = fixtureRepository
    let targets: [[String: Any]] = [
        ["name": "RouteExample", "module_type": "SwiftTarget", "path": "Sources/RouteExample",
         "sources": ["RouteExample.swift", "Nested/Extra.swift"]],
        ["name": "RouteDemo", "module_type": "SwiftTarget", "path": "Sources/RouteDemo",
         "sources": ["RouteDemo.swift"]],
        ["name": "RouteTests", "module_type": "SwiftTarget", "path": "Tests/RouteTests",
         "sources": ["RouteTests.swift", "Scenarios/NoPathTests.swift"]],
        ["name": "SpecLinkTests", "module_type": "SwiftTarget", "path": "Tests/SpecLinkTests",
         "sources": ["SpecLinkTests.swift"]]
    ]
    let bytes = try JSONSerialization.data(withJSONObject: ["path": repository.path, "targets": targets])
    #expect(Set(try PackageSources.routeFixture(bytes, repository: repository)) == [
        "Sources/RouteExample/RouteExample.swift", "Sources/RouteExample/Nested/Extra.swift",
        "Sources/RouteDemo/RouteDemo.swift", "Tests/RouteTests/RouteTests.swift",
        "Tests/RouteTests/Scenarios/NoPathTests.swift"
    ])
    let missing = try JSONSerialization.data(withJSONObject: ["path": repository.path, "targets": Array(targets.prefix(2))])
    #expect(throws: Catalog.Problem.self) { try PackageSources.routeFixture(missing, repository: repository) }
}

@Test
func routeHostRequiresTheRepositorySourceTrees() throws {
    let manager = FileManager.default
    let base = ProcessInfo.processInfo.environment["TMPDIR"].map { URL(fileURLWithPath: $0) }
        ?? manager.temporaryDirectory
    let root = base.appendingPathComponent(UUID().uuidString)
    let host = root.appendingPathComponent("Host")
    try manager.createDirectory(at: host, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: root) }
    var targets = [[String: Any]]()
    for name in ["RouteExample", "RouteDemo", "RouteTests"] {
        let relative = (name == "RouteTests" ? "Tests/" : "Sources/") + name
        let directory = root.appendingPathComponent(relative)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data().write(to: directory.appendingPathComponent("Example.swift"))
        targets.append(["name": name, "module_type": "SwiftTarget", "path": relative, "sources": ["Example.swift"]])
    }
    for folder in ["Tests", "Sources"] {
        try manager.createSymbolicLink(at: host.appendingPathComponent(folder),
                                      withDestinationURL: root.appendingPathComponent(folder))
    }
    let bytes = try JSONSerialization.data(withJSONObject: ["path": host.path, "targets": targets])
    let paths = try PackageSources.routeFixture(bytes, repository: root)
    #expect(paths.contains("Sources/RouteExample/Example.swift"))
    try manager.removeItem(at: host.appendingPathComponent("Sources"))
    try manager.copyItem(at: root.appendingPathComponent("Sources"), to: host.appendingPathComponent("Sources"))
    #expect(throws: Catalog.Problem.self) { try PackageSources.routeFixture(bytes, repository: root) }
}
