import CatalogModel
import Foundation
import OutcomeCommand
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

    func verify(_ data: Data, namespace: String, forwardedBy device: String? = nil) throws {
        try require(Catalog.sha256(data) == digest, "stale Swift declaration digest")
        let source = try text(data)
        let file = Parser.parse(source: source)
        guard let device else { return try verifyOwner(file, namespace: namespace) }
        try require(!file.hasError, "invalid Swift device syntax")
        // The reviewed source now supplies the device. The build tool supplies
        // the command, which must have a single owner and the expected site.
        let types = file.statements.compactMap { $0.item.as(ClassDeclSyntax.self) }
        let adapter = try only(types, matching: { $0.name.text == device }, label: "forwarded device")
        try require(adapter.inheritanceClause?.inheritedTypes.contains {
            ["OutcomeDevice", "SpecLink.OutcomeDevice"].contains($0.type.trimmedDescription)
        } == true, "expected an OutcomeDevice adapter")
        let methods = adapter.memberBlock.members.compactMap { $0.decl.as(FunctionDeclSyntax.self) }
        let perform = try only(methods, matching: { $0.name.text == "perform" }, label: "device.perform")
        try require(perform.body != nil && !perform.modifiers.contains { ["static", "class"].contains($0.name.text) },
                    "expected an instance effect entry")
        let command = OutcomeCommand.forwarded(namespace: namespace, owner: type, device: device)
        try verifyOwner(Parser.parse(source: source + "\n" + command), namespace: namespace)
    }

    private func verifyOwner(_ tree: SourceFileSyntax, namespace: String) throws {
        let parts = site.split(separator: ".", omittingEmptySubsequences: false)
        try require(parts.count == 2 && parts[0] == namespace && swiftMember(String(parts[1])) && swiftType(type),
                    "invalid Swift site or type")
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
