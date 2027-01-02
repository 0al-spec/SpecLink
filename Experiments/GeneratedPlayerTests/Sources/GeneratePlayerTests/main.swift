import Foundation
import ScenarioProjection
import SwiftProofBindings

// Resolve reviewed links and typed source locations before any test is compiled.
// A BDD title is never used as an identifier or as an expectation.
struct Binding: Encodable {
    let scenario: SwiftScenarioAddress
    let criterion: SwiftCriterionAddress
    let properties: [String]
}

struct Catalog: Encodable {
    let passportID, passportDigest, binding, criterion, probe: String
    let rows: [Binding]
}

func resolve(_ configuration: URL) throws -> Catalog {
    let map = try Projection.read(configuration: configuration)
    let root = configuration.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let bytes = try Data(contentsOf: root.appendingPathComponent(map.nodePath))
    let node = try SwiftProofNode.load(bytes, id: map.nodeID, digest: map.nodeDigest)
    guard let probe = map.probe, node.scenarios.count == map.scenarios.count else {
        throw Invalid("expected a complete outcome map")
    }
    let rows = try map.scenarios.map { entry in
        let scenario = try node.scenario(id: entry.id)
        let criterion = try node.criterion(at: entry.acceptance)
        guard scenario.steps.map(\.text) == entry.steps, scenario.title == entry.title else {
            throw Invalid("scenario differs from the declaration: \(entry.id)")
        }
        return Binding(scenario: scenario, criterion: criterion, properties: entry.criteria)
    }
    return Catalog(passportID: map.passportID, passportDigest: map.passportDigest, binding: map.binding,
                   criterion: map.criterion, probe: probe, rows: rows)
}

/// A changed node is diagnostic only. Even with the same IDs and a freshly
/// computed digest it cannot confer credit under the reviewed revision.
func rejectChange(_ bytes: Data, pinned: Catalog) throws {
    guard let first = pinned.rows.first else { throw Invalid("empty binding inventory") }
    let node = try SwiftProofNode.load(bytes, id: first.scenario.nodeID, digest: SwiftProofNode.digest(of: bytes))
    for row in pinned.rows {
        let reference = row.scenario
        let current = try node.scenario(id: reference.id)
        for (index, step) in reference.steps.enumerated() {
            guard current.steps.indices.contains(index), step == current.steps[index] else {
                throw Invalid("\(reference.id) \(step.pointer)")
            }
        }
        if current.steps.count > reference.steps.count {
            throw Invalid("\(reference.id) \(current.steps[reference.steps.count].pointer)")
        }
    }
    throw Invalid("unreviewed declaration revision")
}

do {
    let arguments = CommandLine.arguments.dropFirst()
    guard let path = arguments.first else { throw Invalid("expected PlayerResume configuration path") }
    let configuration = URL(fileURLWithPath: path)
    let catalog = try resolve(configuration)
    switch arguments.count {
    case 1:
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        FileHandle.standardOutput.write(try encoder.encode(catalog))
    case 2:
        let candidate = URL(fileURLWithPath: arguments[2])
        try rejectChange(Data(contentsOf: candidate), pinned: catalog)
    default:
        let table = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
        let source = try generate(table, catalog: catalog, configuration: configuration,
                                  selected: Array(arguments.dropFirst(2)))
        FileHandle.standardOutput.write(Data(source.utf8))
    }
} catch {
    FileHandle.standardError.write(Data("GeneratePlayerTests: \(error)\n".utf8))
    exit(1)
}
