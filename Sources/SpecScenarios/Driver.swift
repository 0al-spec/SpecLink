import Foundation
import ScenarioProjection

@main
enum ScenarioCLI {
    static func main() {
        do {
            let args = Array(CommandLine.arguments.dropFirst())
            guard args.count == 2 else {
                throw Invalid("usage: spec-scenarios --explain|--outcome-catalog SpecScenarios.json | spec-scenarios SpecScenarios.json output.swift")
            }
            if args[0] == "--explain" || args[0] == "--outcome-catalog" {
                let catalog = try Projection.read(configuration: URL(fileURLWithPath: args[1]))
                let data = try args[0] == "--explain" ? catalog.explanation() : catalog.outcomeCatalog()
                try FileHandle.standardOutput.write(contentsOf: data)
            } else {
                let declaration = URL(fileURLWithPath: args[0])
                let output = URL(fileURLWithPath: args[1]).standardizedFileURL
                let (catalog, files) = try Projection.snapshot(configuration: declaration)
                guard !files.keys.contains(where: { $0.standardizedFileURL.path == output.path }) else {
                    throw Invalid("output shadows a scenario input")
                }
                try catalog.source.write(to: output, atomically: true, encoding: .utf8)
            }
        } catch {
            FileHandle.standardError.write(Data("spec-scenarios: \(error)\n".utf8))
            exit(1)
        }
    }
}
