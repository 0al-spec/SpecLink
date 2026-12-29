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
        var destination = 4
        switch (arguments.first, arguments.count) {
        case ("generate", 5), ("verify", 5):
            projection = try CatalogProjection.generate(workspace: file(1), passport: read(2), mapping: read(3))
        case ("generate-trial", 5), ("verify-trial", 5), ("generate-trial", 7), ("verify-trial", 7):
            let reader = arguments.count == 7 ? NativeReader(python: file(5), specGraph: file(6)) : nil
            projection = try CatalogProjection.trial(workspace: file(1), passport: read(2), mapping: read(3),
                                                     validate: reader.map { $0.validateTrial })
        case ("generate-native", 8), ("verify-native", 8):
            destination = 5
            let reader = NativeReader(python: file(6), specGraph: file(7))
            let input = CatalogProjection.NativeInput(declaration: try read(4), validate: reader.validate)
            projection = try CatalogProjection.project(workspace: file(1), passport: read(2),
                                                       mapping: read(3), native: input)
        case ("generate-local", 5), ("verify-local", 5):
            projection = try CatalogProjection.local(passport: read(1), plan: read(2), mapping: read(3))
        case ("emit-swift", 3):
            let catalog = try Catalog.read(read(1))
            try catalog.generatedSource.write(to: file(2), atomically: true, encoding: .utf8)
            return
        case ("emit-flow", 4):
            let catalog = try Catalog.read(read(1))
            try catalog.decisionAdapter(mapping: read(2)).write(to: file(3), atomically: true, encoding: .utf8)
            return
        default:
            throw Catalog.Problem("Usage: spec-catalog generate|verify WORKSPACE PASSPORT MAPPING CATALOG, " +
                "generate-native|verify-native WORKSPACE PASSPORT MAPPING CAPABILITIES CATALOG PYTHON SPECGRAPH, " +
                "generate-trial|verify-trial WORKSPACE PASSPORT MAPPING CATALOG [PYTHON SPECGRAPH], " +
                "generate-local|verify-local PASSPORT PLAN MAPPING CATALOG, emit-swift CATALOG OUTPUT, " +
                "or emit-flow CATALOG MAPPING OUTPUT (manual Flow types). For Swift declarations: " +
                "spec-index --emit-flow ROOT PACKAGE_DESCRIPTION CATALOG MAPPING OUTPUT")
        }
        if arguments[0].hasPrefix("verify") {
            try CatalogProjection.verify(read(destination), against: projection)
        } else {
            try projection.write(to: file(destination), options: .atomic)
        }
        let catalog = try Catalog.read(projection)
        if let contract = catalog.contract {
            print("\(contract.node) \(contract.scenario) \(catalog.digest)")
        } else if let trial = catalog.trial {
            print("\(trial.node) \(trial.scenario) \(trial.reviewState.rawValue) \(catalog.digest)")
        } else {
            print("\(catalog.passport.id) \(catalog.sites[0].binding) \(catalog.digest)")
        }
    }
}
