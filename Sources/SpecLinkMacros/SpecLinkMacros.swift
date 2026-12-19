import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

private struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
}

private func siteReference(_ attribute: AttributeSyntax) throws -> ExprSyntax {
    guard case .argumentList(let arguments) = attribute.arguments,
          arguments.count == 1,
          let expression = arguments.first?.expression,
          let member = expression.as(MemberAccessExprSyntax.self),
          member.base?.is(DeclReferenceExprSyntax.self) == true,
          member.declName.argumentNames == nil else {
        throw Problem("Use a generated reference such as RouteSpec.selection.")
    }
    return expression.trimmed
}

private func identifierName(_ token: TokenSyntax) -> String {
    let text = token.text
    return text.hasPrefix("`") && text.hasSuffix("`") ? String(text.dropFirst().dropLast()) : text
}

private func declarationSymbol(_ function: FunctionDeclSyntax, context: some MacroExpansionContext) -> String {
    let owners = context.lexicalContext.reversed().compactMap { syntax -> String? in
        if let type = syntax.as(StructDeclSyntax.self) { return identifierName(type.name) }
        if let type = syntax.as(ClassDeclSyntax.self) { return identifierName(type.name) }
        if let type = syntax.as(EnumDeclSyntax.self) { return identifierName(type.name) }
        if let type = syntax.as(ActorDeclSyntax.self) { return identifierName(type.name) }
        if let type = syntax.as(ExtensionDeclSyntax.self) { return type.extendedType.trimmedDescription }
        return nil
    }
    return (owners + [identifierName(function.name)]).joined(separator: ".")
}

struct ImplementsMacro: PeerMacro {
    static func expansion(
        of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard declaration.is(FunctionDeclSyntax.self) else {
            throw Problem("This prototype supports function declarations only.")
        }
        _ = try siteReference(node)
        return []
    }
}

struct ScopeMacro: BodyMacro {
    static func expansion(
        of node: AttributeSyntax,
        providingBodyFor declaration: some DeclSyntaxProtocol & WithOptionalCodeBlockSyntax,
        in context: some MacroExpansionContext
    ) throws -> [CodeBlockItemSyntax] {
        guard let function = declaration.as(FunctionDeclSyntax.self),
              let body = function.body else {
            throw Problem("@SpecScope requires a function body.")
        }
        let reference = try siteReference(node)
        guard let location = context.location(of: function.funcKeyword, at: .afterLeadingTrivia,
                                              filePathMode: .filePath) else {
            throw Problem("@SpecScope requires a known Swift source declaration.")
        }
        let symbol = declarationSymbol(function, context: context)
        // Do not wrap the application code in a closure. Keep throws, isolation and defer in place.
        let mark: CodeBlockItemSyntax = """
            SpecLink.SpecRuntime.enter(\(reference), source: .init(path: \(location.file), symbol: \(literal: symbol), line: \(location.line), column: \(location.column)))
            """
        if function.signature.returnClause != nil, body.statements.count == 1,
           let item = body.statements.first, case .expr(let expression) = item.item {
            return [mark, "return \(expression)"]
        }
        return [mark] + Array(body.statements)
    }
}

/// The generator owns the types of the ports. This macro refers to the generated type
/// using the same convention for every site. It never reads the catalog or a container.
struct ObjectMacro: MemberMacro, MemberAttributeMacro {
    static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo _: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let object = declaration.as(StructDeclSyntax.self) else {
            throw Problem("@SpecObject supports a struct with one callAsFunction method.")
        }
        let members = object.memberBlock.members.map(\.decl)
        let methods = members.compactMap { $0.as(FunctionDeclSyntax.self) }
            .filter { $0.name.text == "callAsFunction" }
        guard methods.count == 1, let method = methods.first, method.body != nil,
              !method.modifiers.contains(where: { $0.name.text == "static" }) else {
            throw Problem("Declare one nonstatic callAsFunction method inside the struct.")
        }
        guard !members.contains(where: { $0.is(InitializerDeclSyntax.self) }) else {
            throw Problem("@SpecObject supplies init(_:) for the generated Dependencies.")
        }
        for member in members {
            if let property = member.as(VariableDeclSyntax.self),
               !property.modifiers.contains(where: { $0.name.text == "static" }),
               property.bindings.contains(where: { binding in
                   guard let block = binding.accessorBlock else { return true }
                   guard case .accessors(let accessors) = block.accessors else { return false }
                   return accessors.contains { ["willSet", "didSet"].contains($0.accessorSpecifier.text) }
               }) {
                throw Problem("Declare dependencies in the catalog. Keep request data in callAsFunction parameters.")
            }
        }
        let ref = try siteReference(node)
        guard let member = ref.as(MemberAccessExprSyntax.self), let base = member.base else {
            throw Problem("Expected a reference such as RouteSpec.selection.")
        }
        let site = identifierName(member.declName.baseName)
        let stem = site.prefix(1).uppercased() + site.dropFirst()
        let typeName = stem + "Dependencies"
        let sourceName = stem + "Source"
        let visibility = object.modifiers.first {
            $0.name.text == "public" || $0.name.text == "package"
        }.map { $0.name.text + " " } ?? ""
        return [
            "\(raw: visibility)typealias Dependencies = \(base.trimmed).\(raw: typeName)",
            "private let deps: Dependencies",
            "\(raw: visibility)init(_ dependencies: Dependencies) { self.deps = dependencies }",
            "\(raw: visibility)init(from source: some \(base.trimmed).\(raw: sourceName)) { self.deps = Dependencies(from: source) }"
        ]
    }

    static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        guard let method = member.as(FunctionDeclSyntax.self),
              method.name.text == "callAsFunction" else { return [] }
        let site = try siteReference(node)
        return ["@SpecScope(\(site))"]
    }
}

@main
struct SpecLinkPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [ScopeMacro.self, ImplementsMacro.self, ObjectMacro.self]
}
