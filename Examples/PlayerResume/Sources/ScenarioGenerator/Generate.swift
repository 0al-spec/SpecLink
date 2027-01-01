import Foundation
import ScenarioProjection

/// Compatibility with the six inputs pinned by the outcome history tool.
/// The command declaration lives next to the selected adapter package.
@main
enum ScenarioGenerator {
    static let configuration = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("SpecScenarios.json")

    static func main() {
        do {
            var args = Array(CommandLine.arguments.dropFirst())
            let explain = args.first == "--explain"
            if explain { args.removeFirst() }
            let result: Projection
            if explain && args.isEmpty {
                result = try Projection.read(configuration: URL(fileURLWithPath: "Examples/PlayerResume/SpecScenarios.json"))
            } else {
                if args.count != 6 + (explain ? 0 : 1) && args.count != 7 + (explain ? 0 : 1) {
                    throw Invalid("expected [--explain] scenarios.json node.yaml passport.json pilot.py bindings.json contracts.json [Video.swift] [output.swift]")
                }
                let files = args.map { URL(fileURLWithPath: $0).standardizedFileURL }
                let inputs = Array(files.dropLast(explain ? 0 : 1))
                let declaration = inputs.count == 7 ? inputs[6] : inputs[5].deletingLastPathComponent()
                    .appendingPathComponent("Sources/Demo/Video.swift")
                result = try Projection.explicit(configuration: configuration, inputs: inputs.prefix(6).map(readFile),
                                                 declaration: readFile(declaration))
                if !explain {
                    let output = files[inputs.count]
                    guard !inputs.contains(output), output != declaration, output != configuration else {
                        throw Invalid("output shadows a scenario input")
                    }
                    try result.source.write(to: output, atomically: true, encoding: .utf8)
                }
            }
            if explain { try FileHandle.standardOutput.write(contentsOf: result.outcomeCatalog()) }
        } catch {
            FileHandle.standardError.write(Data("ScenarioGenerator: \(error)\n".utf8))
            exit(1)
        }
    }
}
