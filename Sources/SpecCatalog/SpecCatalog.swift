import CatalogModel
import Foundation
import SpecEvidence

@main
enum SpecCatalog {
    static func main() {
        do {
            try run(Array(CommandLine.arguments.dropFirst()))
        } catch {
            FileHandle.standardError.write(Data("spec-catalog: \(error)\n".utf8))
            exit(1)
        }
    }

    static func run(_ arguments: [String]) throws {
        guard arguments.count == 5, ["generate", "verify"].contains(arguments[0]) else {
            throw Catalog.Problem("usage: spec-catalog generate|verify WORKSPACE PASSPORT MAPPING CATALOG")
        }
        func file(_ i: Int) -> URL { URL(fileURLWithPath: arguments[i]) }
        let projection = try CatalogProjection.generate(
            workspace: file(1), passport: Data(contentsOf: file(2)), mapping: Data(contentsOf: file(3)))
        if arguments[0] == "verify" {
            try CatalogProjection.verify(Data(contentsOf: file(4)), against: projection)
        } else {
            try projection.write(to: file(4), options: .atomic)
        }
        let catalog = try Catalog.read(projection)
        print("\(catalog.contract.node) \(catalog.contract.scenario) \(catalog.digest)")
    }
}
