import CatalogModel
import Foundation

do {
    guard (3...4).contains(CommandLine.arguments.count) else {
        throw Catalog.Problem("usage: ArchitectureBinding ROOT PIN.json [OBSERVATIONS.json]")
    }
    let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let pin = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
    let binding = try CheckedJSON.decode(Binding.self, from: pin)
    let report = try binding.check(in: root)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    let output: Data
    if CommandLine.arguments.count == 4 {
        let bytes = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[3]))
        let run = try CheckedJSON.decode(ObservationRun.self, from: bytes)
        output = try encoder.encode(run.measure(at: report))
    } else {
        output = try encoder.encode(report)
    }
    FileHandle.standardOutput.write(output + Data([10]))
} catch {
    FileHandle.standardError.write(Data("binding refused: \(error)\n".utf8))
    exit(1)
}
