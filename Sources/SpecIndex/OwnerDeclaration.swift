import CatalogModel
import Foundation
import SwiftSyntax

/// A passport symbol names the method without parameter types. Never let Swift overload
/// resolution silently choose between two methods with that same source identity.
final class OwnerDeclaration: SyntaxVisitor {
    private let owner: String
    private var declarations = 0
    private var aliases: [String: Set<String>] = [:]
    private var extended = Set<String>()

    init(_ binding: Catalog.ClientBinding.Owner) {
        owner = binding.typeName
        super.init(viewMode: .sourceAccurate)
    }

    // Resolve the names only after walking every source. Extensions can precede the typealias.
    var hasUniqueOwner: Bool {
        guard declarations == 1 else { return false }
        var names: Set<String> = [owner]
        var pending = [owner]
        while let target = pending.popLast() {
            for name in aliases[target] ?? [] where names.insert(name).inserted {
                pending.append(name)
            }
        }
        return names.isDisjoint(with: extended)
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        if identifier(node.name) == owner {
            declarations += 1
            if node.memberBlock.members.count != 1 { extended.insert(owner) }
        }
        return .visitChildren
    }

    override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
        if let target = nominal(node.initializer.value) {
            aliases[target, default: []].insert(identifier(node.name))
        }
        return .visitChildren
    }

    override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
        if let type = nominal(node.extendedType), node.memberBlock.members.contains(where: { member in
            if let fn = member.decl.as(FunctionDeclSyntax.self) { return identifier(fn.name) == "callAsFunction" }
            return member.decl.is(IfConfigDeclSyntax.self) || member.decl.is(InitializerDeclSyntax.self)
        }) {
            extended.insert(type)
        }
        return .visitChildren
    }

    private func nominal(_ type: TypeSyntax) -> String? {
        if let simple = type.as(IdentifierTypeSyntax.self) { return identifier(simple.name) }
        if let qualified = type.as(MemberTypeSyntax.self) { return identifier(qualified.name) }
        return nil
    }

    private func identifier(_ token: TokenSyntax) -> String {
        token.text.trimmingCharacters(in: CharacterSet(charactersIn: "`"))
    }
}
