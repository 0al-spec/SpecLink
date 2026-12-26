import CatalogModel
import Foundation

do {
    guard CommandLine.arguments.count == 3 else {
        throw Catalog.Problem("usage: ArchitectureBinding ROOT PIN.json")
    }
    let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let pin = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
    let binding = try CheckedJSON.decode(Binding.self, from: pin)
    let report = try binding.check(in: root)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    FileHandle.standardOutput.write(try encoder.encode(report) + Data([10]))
} catch {
    FileHandle.standardError.write(Data("binding refused: \(error)\n".utf8))
    exit(1)
}
