import CatalogModel
import SwiftSyntax

/// A checked source declaration. No runtime site, sample or test verdict is implied.
struct ExplicitRole: Encodable {
    let role, reference, element: String
    let path, symbol: String
    let line, column: Int
    let inputType, resultType: String
    let inputMember: String?
}

enum RoleMarker: String {
    case consumer = "Consumes"
    case output = "Produces"

    init?(_ attribute: AttributeSyntax) {
        let name = attribute.attributeName
        let token = name.as(IdentifierTypeSyntax.self)?.name ?? name.as(MemberTypeSyntax.self)?.name
        guard let token else { return nil }
        self.init(rawValue: token.text.filter { $0 != "`" })
    }

    func check(_ attribute: AttributeSyntax, catalog: Catalog, client: Catalog.ClientBinding,
               inputMember: String, file: String, locations: SourceLocationConverter) throws -> ExplicitRole {
        let role = self == .consumer ? client.consumer : client.output
        let reference = "\(catalog.namespace).\(self == .consumer ? "consumerRole" : "outputRole")"
        let anchor = role.anchor
        let name = attribute.attributeName.trimmedDescription
        guard [rawValue, "SpecLink." + rawValue].contains(name),
              let list = attribute.parent?.as(AttributeListSyntax.self),
              let function = list.parent?.as(FunctionDeclSyntax.self),
              function.parent?.parent?.parent?.is(SourceFileSyntax.self) == true else {
            throw Catalog.Problem("@\(rawValue) expected a top-level function and an unqualified or SpecLink attribute")
        }
        guard file == anchor.path, function.name.text == anchor.symbol else {
            throw Catalog.Problem("@\(rawValue) expected \(anchor.path):\(anchor.symbol)")
        }
        guard list.compactMap({ $0.as(AttributeSyntax.self).flatMap(RoleMarker.init) }).filter({ $0 == self }).count == 1 else {
            throw Catalog.Problem("duplicate @\(rawValue) on \(anchor.symbol)")
        }
        guard case .argumentList(let arguments) = attribute.arguments,
              arguments.count == (self == .consumer ? 2 : 1),
              let first = arguments.first, first.label == nil,
              let ref = first.expression.as(MemberAccessExprSyntax.self),
              let base = ref.base?.as(DeclReferenceExprSyntax.self), base.argumentNames == nil,
              ref.declName.argumentNames == nil, "\(base.baseName.text).\(ref.declName.baseName.text)" == reference else {
            throw Catalog.Problem("@\(rawValue) expected \(reference) on \(anchor.symbol)")
        }
        let signature = function.signature
        guard let argument = signature.parameterClause.parameters.first,
              let result = signature.returnClause?.type else {
            throw Catalog.Problem("@\(rawValue) expected an explicit input and result for \(anchor.symbol)")
        }
        let input = argument.type.trimmedDescription
        if self == .consumer {
            guard let value = arguments.last, value.label?.text == "input",
                  let key = value.expression.as(KeyPathExprSyntax.self),
                  let root = key.root?.as(IdentifierTypeSyntax.self), root.genericArgumentClause == nil,
                  root.name.text == input, key.components.count == 1,
                  let property = key.components.first?.component.as(KeyPathPropertyComponentSyntax.self),
                  property.declName.baseName.text == inputMember,
                  property.declName.argumentNames == nil, property.genericArgumentClause == nil else {
                throw Catalog.Problem("@Consumes expected direct input \\\(input).\(inputMember) on \(anchor.symbol)")
            }
        }
        let site = locations.location(for: function.funcKeyword.positionAfterSkippingLeadingTrivia)
        return ExplicitRole(role: self == .consumer ? "consumer" : "output", reference: reference, element: role.element,
                            path: file, symbol: anchor.symbol, line: site.line, column: site.column,
                            inputType: input, resultType: result.trimmedDescription,
                            inputMember: self == .consumer ? inputMember : nil)
    }
}
