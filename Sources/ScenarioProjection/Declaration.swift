import CatalogModel
import Foundation
import SwiftParser
import SwiftSyntax

public struct Invalid: Error, CustomStringConvertible {
    public let description: String
    public init(_ reason: String) { description = reason }
}

func require(_ condition: Bool, _ reason: String) throws {
    if !condition { throw Invalid(reason) }
}

public func digest(_ data: Data) -> String { Catalog.sha256(data) }

struct Declaration: Decodable {
    let path, digest, type, site: String

    func verify(_ data: Data, namespace: String) throws {
        try require(Catalog.sha256(data) == digest, "stale Swift declaration digest")
        let parts = site.split(separator: ".", omittingEmptySubsequences: false)
        try require(parts.count == 2 && parts[0] == namespace && swiftMember(String(parts[1])) && swiftType(type),
                    "invalid Swift site or type")
        let tree = Parser.parse(source: try text(data))
        try require(!tree.hasError, "invalid Swift declaration syntax")
        let declarations = tree.statements.compactMap { $0.item.as(StructDeclSyntax.self) }
        let owners = declarations.filter { $0.name.text == type }
        let marked = declarations.flatMap { owner in
            owner.attributes.compactMap { $0.as(AttributeSyntax.self) }.filter { attribute in
                ["SpecObject", "SpecLink.SpecObject"].contains(attribute.attributeName.trimmedDescription)
            }.map { (owner, $0) }
        }
        let problem = "expected @SpecObject(\(site)) on \(type)"
        let matches = marked.filter { _, attribute in
            guard case let .argumentList(arguments) = attribute.arguments,
                  let arg = arguments.first, arg.label == nil,
                  let ref = arg.expression.as(MemberAccessExprSyntax.self),
                  let base = ref.base?.as(DeclReferenceExprSyntax.self),
                  base.argumentNames == nil, ref.declName.argumentNames == nil else { return false }
            guard base.baseName.text == namespace && ref.declName.baseName.text == parts[1] else { return false }
            if arguments.count == 1 { return true }
            guard arguments.count == 2, let contract = arguments.last, contract.label?.text == "contract",
                  let value = contract.expression.as(MemberAccessExprSyntax.self),
                  value.declName.baseName.text == "self", value.declName.argumentNames == nil,
                  let rule = value.base?.as(DeclReferenceExprSyntax.self),
                  rule.argumentNames == nil, swiftType(rule.baseName.text) else { return false }
            return true
        }
        guard owners.count == 1, matches.count == 1, let owner = matches.first?.0,
              owner.name.text == type,
              marked.filter({ $0.0.name.text == type }).count == 1 else { throw Invalid(problem) }
        let commands = owner.memberBlock.members.compactMap { $0.decl.as(FunctionDeclSyntax.self) }
            .filter { $0.name.text == "callAsFunction" }
        guard commands.count == 1, let command = commands.first, command.body != nil,
              !command.modifiers.contains(where: { $0.name.text == "static" }) else {
            throw Invalid("expected one instance entry \(type).callAsFunction")
        }
    }
}

func text(_ data: Data) throws -> String {
    guard let source = String(data: data, encoding: .utf8) else { throw Invalid("invalid UTF-8 input") }
    return source
}

func swiftType(_ name: String) -> Bool {
    let reserved = ["Self", "Type", "Protocol", "Any", "String", "Sendable", "Hashable", "Testing",
                    "SpecScenario", "VerifiesScenario", "TestTrait", "Trait", "Test", "Swift"]
    return !reserved.contains(name) &&
        name.range(of: #"^[A-Z][A-Za-z0-9]*\z"#, options: .regularExpression) != nil
}

func swiftMember(_ name: String) -> Bool {
    guard name.range(of: #"^[a-z][A-Za-z0-9]*\z"#, options: .regularExpression) != nil,
          name != "all" && name != "self" && name != "init" && name != "deinit" else { return false }
    let file = Parser.parse(source: "struct Keys { static let \(name) = 0 }")
    return !file.hasError
}
