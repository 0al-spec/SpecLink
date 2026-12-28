import Foundation
import SwiftParser
import SwiftSyntax

private struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

struct Role: Decodable {
    struct Anchor: Decodable { let module, path, symbol: String }
    let anchor: Anchor
}
struct Snapshot: Decodable {
    struct Client: Decodable { let decision, consumer, output: Role }
    let client: Client
}

func stage(_ arguments: [String]) throws {
    guard arguments.count == 5 else { throw Problem("Usage: role-index CATALOG CLIENT ALIASES ANNOTATED") }
    let catalog = try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[1])))
    let roles = catalog.client
    let entries = [("decision", roles.decision, "TrialDecision", "FlowDecision"),
                   ("consumer", roles.consumer, "TrialConsumer", "FlowInput"),
                   ("output", roles.output, "TrialOutput", "FlowOutput")]
    let path = roles.decision.anchor.path
    guard path.hasPrefix("Sources/\(roles.decision.anchor.module)/"), !path.contains(".."),
          Set(entries.map { $0.1.anchor.symbol }).count == entries.count else {
        throw Problem("Expected three distinct free functions in one client file")
    }
    let source = URL(fileURLWithPath: arguments[2]).appendingPathComponent(path)
    let output = URL(fileURLWithPath: arguments[3])
    let annotated = URL(fileURLWithPath: arguments[4])
    let file = Parser.parse(source: try String(contentsOf: source, encoding: .utf8))
    guard !file.hasError else { throw Problem("Invalid Swift in \(path)") }
    let functions = file.statements.compactMap { $0.item.as(FunctionDeclSyntax.self) }
    var insertions: [Int: String] = [:]
    var aliases = ""
    for (role, selection, tag, alias) in entries {
        let anchor = selection.anchor
        let location = "\(role) \(anchor.path):\(anchor.symbol)"
        let matches = functions.filter { $0.name.text == anchor.symbol }
        guard anchor.path == path, anchor.module == roles.decision.anchor.module, matches.count == 1,
              let fn = matches.first else { throw Problem("Missing or ambiguous \(location)") }
        let signature = fn.signature
        guard fn.genericParameterClause == nil, signature.effectSpecifiers == nil,
              signature.parameterClause.parameters.count == 1,
              let argument = signature.parameterClause.parameters.first,
              argument.firstName.text == "_", argument.ellipsis == nil,
              let result = signature.returnClause?.type else {
            throw Problem("Expected a synchronous unary function at \(location)")
        }
        insertions[fn.positionAfterSkippingLeadingTrivia.utf8Offset] = "@\(tag)\n"
        // A direct build-tool alternative for the same declarations. Never compiled into the macro client.
        let type = role == "consumer" ? argument.type : result
        aliases += "typealias \(alias) = \(type.trimmedDescription)\n"
    }
    var bytes = Array(file.description.utf8)
    for (offset, text) in insertions.sorted(by: { $0.key > $1.key }) {
        bytes.insert(contentsOf: text.utf8, at: offset)
    }
    try Data(aliases.utf8).write(to: output, options: .withoutOverwriting)
    try Data("import TrialSurface\n".utf8 + bytes).write(to: annotated, options: .withoutOverwriting)
}

do {
    try stage(CommandLine.arguments)
} catch {
    FileHandle.standardError.write(Data("role-index: \(error)\n".utf8))
    exit(1)
}
