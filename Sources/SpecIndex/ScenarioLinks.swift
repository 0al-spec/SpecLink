import CatalogModel
import Foundation
import ScenarioProjection
import SwiftSyntax

/// Source declarations only. These never receive a test obligation code or a runner result.
struct ScenarioLink: Encodable {
    let reference, scenario, node, acceptance: String
    let path, symbol: String
    let line, column: Int
}

struct ClientScenarios {
    let projection: Projection
    let sources: [String: String]

    static func read(root: URL, catalog: Catalog) throws -> Self? {
        let config = root.appendingPathComponent("SpecScenarios.json")
        guard FileManager.default.fileExists(atPath: config.path) else { return nil }
        let (projection, inputs) = try Projection.snapshot(configuration: config)
        let site = catalog.sites[0]
        guard projection.namespace == catalog.namespace,
              projection.site == "\(catalog.namespace).\(site.name)",
              projection.module == nil || projection.module == site.anchor.module,
              projection.declarationPath == site.anchor.path,
              projection.owner + ".callAsFunction" == site.anchor.symbol,
              projection.passportPath == "passport.json",
              projection.passportID == catalog.passport.id,
              projection.passportDigest == catalog.passport.digest,
              projection.binding == site.binding, projection.element == site.element,
              site.criteria.contains(projection.criterion) else {
            throw Catalog.Problem("Scenario declaration does not match the client catalog")
        }
        var sources: [String: String] = [:]
        for (url, digest) in inputs {
            let path = try RepositoryPath.relative(url.path, to: root)
            sources[path] = digest
        }
        return Self(projection: projection, sources: sources)
    }
}

extension Index {
    func scenarioLink(_ call: FunctionCallExprSyntax, on function: FunctionDeclSyntax,
                      at location: SourceLocation) -> Bool {
        guard let member = call.arguments.first?.expression.as(MemberAccessExprSyntax.self),
              let group = member.base?.as(MemberAccessExprSyntax.self),
              group.declName.baseName.text == "scenarios" else { return false }
        guard let projection = clientScenarios?.projection,
              call.calledExpression.trimmedDescription == ".verifies",
              call.arguments.count == 1, call.arguments.first?.label == nil, call.trailingClosure == nil,
              member.declName.argumentNames == nil, group.declName.argumentNames == nil,
              let namespace = group.base?.as(DeclReferenceExprSyntax.self), namespace.argumentNames == nil,
              namespace.baseName.text == catalog.namespace,
              function.body != nil, function.parent?.parent?.parent?.is(SourceFileSyntax.self) == true,
              let row = projection.scenarios.first(where: {
                  $0.key == "\(catalog.namespace).scenarios.\(member.declName.baseName.text)"
              }) else {
            problems.append("\(file):\(location.line) unknown scenario key or invalid scenario declaration")
            return true
        }
        scenarioLinks.append(ScenarioLink(reference: row.key, scenario: row.id, node: projection.nodeID,
                                          acceptance: row.acceptance, path: file, symbol: identifierName(function.name),
                                          line: location.line, column: location.column))
        return true
    }
}
