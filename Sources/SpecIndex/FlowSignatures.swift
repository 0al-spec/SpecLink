import CatalogModel
import Foundation
import SwiftSyntax

// Follow only file-scope #if clauses. A method or local declaration cannot be a second free function.
func conditionalNames(in statements: CodeBlockItemListSyntax) -> [String] {
    var names: [String] = []
    for statement in statements {
        guard let block = statement.item.as(IfConfigDeclSyntax.self) else { continue }
        for branch in block.clauses {
            guard let items = branch.elements?.as(CodeBlockItemListSyntax.self) else { continue }
            for item in items {
                if let fn = item.item.as(FunctionDeclSyntax.self) {
                    names.append(fn.name.text.trimmingCharacters(in: CharacterSet(charactersIn: "`")))
                }
            }
            names += conditionalNames(in: items)
        }
    }
    return names
}

extension ClientSources {
    /// Read declaration spellings after validating the local role assignment. No type lookup or overload ranking.
    func flowTypes(_ catalog: Catalog) throws -> Catalog.FlowSource {
        guard let client = catalog.client else { throw Catalog.Problem("Expected a client catalog") }

        let module = client.decision.anchor.module
        guard module.first?.isLetter == true,
              module.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }) else {
            throw Catalog.Problem("Expected an ASCII Swift module identifier for \(client.decision.anchor.path)")
        }

        func signature(_ role: Catalog.ClientBinding.Role) throws -> (argument: String, result: String) {
            let anchor = role.anchor
            let location = "\(role.element) at \(anchor.path):\(anchor.symbol)"
            if let path = conditionalFunctions[anchor.symbol] {
                throw Catalog.Problem("Conditional declaration for \(location) in \(path)")
            }
            guard let matches = functions[anchor.symbol], matches.count == 1, let fn = matches.first else {
                throw Catalog.Problem("Missing or ambiguous declaration for \(location)")
            }
            let signature = fn.signature
            guard fn.body != nil, fn.genericParameterClause == nil, fn.genericWhereClause == nil,
                  fn.modifiers.allSatisfy({ ["internal", "package", "public"].contains($0.name.text) }),
                  fn.attributes.allSatisfy({ item in
                      guard let name = item.as(AttributeSyntax.self)?.attributeName.trimmedDescription else { return false }
                      if client.owner != nil, let marker = item.as(AttributeSyntax.self).flatMap(RoleMarker.init) {
                          return role == (marker == .consumer ? client.consumer : client.output)
                      }
                      return ["Implements", "SpecScope", "SpecLink.Implements", "SpecLink.SpecScope"].contains(name)
                  }),
                  signature.effectSpecifiers == nil, signature.parameterClause.parameters.count == 1,
                  let argument = signature.parameterClause.parameters.first,
                  argument.firstName.text == "_", argument.modifiers.isEmpty, argument.attributes.isEmpty,
                  argument.ellipsis == nil, argument.defaultValue == nil, let result = signature.returnClause?.type else {
                throw Catalog.Problem("Expected a visible synchronous unary function with an unlabeled argument and explicit result for \(location)")
            }

            func nominal(_ type: TypeSyntax, _ position: String) throws -> String {
                guard let id = type.as(IdentifierTypeSyntax.self), id.genericArgumentClause == nil,
                      case let .identifier(name) = id.name.tokenKind, name.first?.isLetter == true,
                      name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }),
                      !["Void", "Never", "init", "Self", "Any", "Fields", "Recording", "BindingError",
                        "Binding", "BindingDependencies", "BindingSource", "_FlowCatalog",
                        "DecisionRecording", "DecisionFlow", "\(catalog.namespace)Flow"].contains(name) else {
                    throw Catalog.Problem("Expected a simple Swift type without generated name collisions for \(location), \(position)")
                }
                return name
            }
            return try (nominal(argument.type, "argument 1"), nominal(result, "result"))
        }

        let choice = try signature(client.decision)
        let input = try signature(client.consumer)
        let output = try signature(client.output)
        guard input.result == output.argument else {
            let upstream = client.consumer.anchor
            let downstream = client.output.anchor
            throw Catalog.Problem("Consumer \(upstream.path):\(upstream.symbol) returns \(input.result), " +
                                  "but output \(downstream.path):\(downstream.symbol) takes \(output.argument)")
        }
        if let ownerSignature {
            guard ownerSignature.argument == choice.result, ownerSignature.result == input.argument else {
                throw Catalog.Problem("Binding must accept \(choice.result) and return \(input.argument)")
            }
        }
        return .declarations(request: choice.argument, decision: choice.result,
                             input: input.argument, output: output.result, handoff: input.result, bindingThrows: ownerSignature?.canThrow ?? true)
    }
}

func writeFlow(_ source: String, to output: URL) throws {
    try writeGeneratedSwift(source, marker: Catalog.flowMarker, to: output)
}

func writeGeneratedSwift(_ source: String, marker: String, to output: URL) throws {
    let bytes = Data(source.utf8)
    guard output.pathExtension == "swift", !output.lastPathComponent.hasPrefix(".") else {
        throw Catalog.Problem("Expected a .swift output path")
    }
    if FileManager.default.fileExists(atPath: output.path) {
        let info = try output.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              try Data(contentsOf: output).starts(with: Data((marker + "\n").utf8)) else {
            throw Catalog.Problem("Refusing to replace unrecognized Swift. Review and move the old file outside " +
                                  "the target, refresh the SwiftPM description and regenerate")
        }
        try bytes.write(to: output, options: .atomic)
    } else {
        try bytes.write(to: output, options: .withoutOverwriting)
    }
}
