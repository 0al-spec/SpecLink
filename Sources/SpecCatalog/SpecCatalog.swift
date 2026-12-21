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
        func file(_ i: Int) -> URL { URL(fileURLWithPath: arguments[i]) }
        func read(_ i: Int) throws -> Data { try Data(contentsOf: file(i)) }
        let projection: Data
        switch (arguments.first, arguments.count) {
        case ("generate", 5), ("verify", 5):
            projection = try CatalogProjection.generate(workspace: file(1), passport: read(2), mapping: read(3))
        case ("generate-local", 5), ("verify-local", 5):
            projection = try CatalogProjection.local(passport: read(1), plan: read(2), mapping: read(3))
        case ("emit-swift", 3):
            let catalog = try Catalog.read(read(1))
            try catalog.generatedSource.write(to: file(2), atomically: true, encoding: .utf8)
            return
        default:
            throw Catalog.Problem("Usage: spec-catalog generate|verify WORKSPACE PASSPORT MAPPING CATALOG, " +
                "generate-local|verify-local PASSPORT PLAN MAPPING CATALOG, or emit-swift CATALOG OUTPUT")
        }
        if arguments[0].hasPrefix("verify") {
            try CatalogProjection.verify(read(4), against: projection)
        } else {
            try projection.write(to: file(4), options: .atomic)
        }
        let catalog = try Catalog.read(projection)
        if let contract = catalog.contract {
            print("\(contract.node) \(contract.scenario) \(catalog.digest)")
        } else {
            print("\(catalog.passport.id) \(catalog.sites[0].binding) \(catalog.digest)")
        }
    }
}
