import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

private struct Unsupported: Error, CustomStringConvertible {
    let description: String
}

struct AliasPeer: PeerMacro {
    static func expansion(
        of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let tag = node.attributeName.trimmedDescription
        guard let function = declaration.as(FunctionDeclSyntax.self),
              function.genericParameterClause == nil, function.signature.effectSpecifiers == nil,
              function.signature.parameterClause.parameters.count == 1,
              let argument = function.signature.parameterClause.parameters.first,
              argument.firstName.text == "_", argument.ellipsis == nil,
              let result = function.signature.returnClause?.type else {
            throw Unsupported(description: "\(tag) requires a synchronous unary function with explicit result")
        }
        let alias: String
        let type: TypeSyntax
        switch tag {
        case "TrialDecision": (alias, type) = ("FlowDecision", result)
        case "TrialConsumer": (alias, type) = ("FlowInput", argument.type)
        case "TrialOutput": (alias, type) = ("FlowOutput", result)
        default: throw Unsupported(description: "Unknown role \(tag)")
        }
        return ["typealias \(raw: alias) = \(type.trimmed)"]
    }
}

@main
struct Plugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [AliasPeer.self]
}
