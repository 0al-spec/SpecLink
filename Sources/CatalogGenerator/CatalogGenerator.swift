import CatalogModel
import Foundation

@main
struct CatalogGenerator {
    static func main() throws {
        guard CommandLine.arguments.count == 3 else {
            throw Catalog.Problem("Usage: CatalogGenerator input.json output.swift")
        }
        let source = URL(fileURLWithPath: CommandLine.arguments[1])
        let target = URL(fileURLWithPath: CommandLine.arguments[2])
        let catalog = try Catalog.read(Data(contentsOf: source))
        try catalog.generatedSource.write(to: target, atomically: true, encoding: .utf8)
    }
}
