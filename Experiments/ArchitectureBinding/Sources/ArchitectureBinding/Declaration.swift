import CatalogModel
import SwiftParser
import SwiftSyntax

struct Declaration: Encodable, Equatable {
    let path, symbol: String
    let line, column: Int

    static func locate(_ symbol: String, in source: String, path: String) throws -> Declaration {
        guard symbol.hasPrefix("let "), symbol.count > 4 else {
            throw Catalog.Problem("unsupported symbol")
        }
        let tree = SwiftParser.Parser.parse(source: source)
        guard !tree.hasError else { throw Catalog.Problem("invalid Swift syntax") }
        let visitor = LocalBindings(name: String(symbol.dropFirst(4)))
        visitor.walk(tree)
        guard let position = visitor.positions.first else { throw Catalog.Problem("missing declaration") }
        guard visitor.positions.count == 1 else { throw Catalog.Problem("ambiguous declaration") }
        let location = SourceLocationConverter(fileName: path, tree: tree).location(for: position)
        return Declaration(path: path, symbol: symbol, line: location.line, column: location.column)
    }
}

private final class LocalBindings: SyntaxVisitor {
    let name: String
    var positions: [AbsolutePosition] = []

    init(name: String) {
        self.name = name
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
        var scope = node.parent?.parent?.parent
        // A conditional compilation clause contributes items to its enclosing scope.
        while let clause = scope?.as(IfConfigClauseSyntax.self) {
            guard let directive = clause.parent?.parent?.as(IfConfigDeclSyntax.self) else {
                return .visitChildren
            }
            scope = directive.parent?.parent?.parent
        }
        guard node.bindingSpecifier.text == "let",
              node.parent?.is(CodeBlockItemSyntax.self) == true,
              scope?.is(CodeBlockSyntax.self) == true || scope?.is(ClosureExprSyntax.self) == true else {
            return .visitChildren
        }
        for binding in node.bindings where binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text == name {
            positions.append(node.bindingSpecifier.positionAfterSkippingLeadingTrivia)
        }
        return .visitChildren
    }
}
