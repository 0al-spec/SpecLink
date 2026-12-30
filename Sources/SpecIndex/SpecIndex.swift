import Foundation
import SwiftParser
import SwiftSyntax
import CatalogModel
import SpecEvidence

// One module per role, free functions plus the callAsFunction entry of a top-level @SpecObject.
// Refuse unsupported attributed methods instead of guessing a runner's test identity.
final class Index: SyntaxVisitor {
    let catalog: Catalog
    let file: String
    let locations: SourceLocationConverter
    var links: [Link] = []
    var scenarioLinks: [ScenarioLink] = []
    let clientScenarios: ClientScenarios?
    var topLevelFunctions: [(name: String, declaration: FunctionDeclSyntax)] = []
    var explicitRoles: [ExplicitRole] = []
    var ownerCalls: [FunctionDeclSyntax] = []
    var problems: [String] = []

    init(catalog: Catalog, file: String, tree: SourceFileSyntax, scenarios: ClientScenarios? = nil) {
        self.clientScenarios = scenarios
        self.catalog = catalog
        self.file = file
        self.locations = SourceLocationConverter(fileName: file, tree: tree)
        super.init(viewMode: .sourceAccurate)
    }

    func identifierName(_ token: TokenSyntax) -> String {
        let text = token.text
        return text.hasPrefix("`") && text.hasSuffix("`") ? String(text.dropFirst().dropLast()) : text
    }

    private func referenceName(_ expression: ExprSyntax?) -> String? {
        guard let ref = expression?.as(MemberAccessExprSyntax.self),
              let base = ref.base?.as(DeclReferenceExprSyntax.self),
              identifierName(base.baseName) == catalog.namespace,
              ref.declName.argumentNames == nil else { return nil }
        return identifierName(ref.declName.baseName)
    }

    private func attributeName(_ attribute: AttributeSyntax) -> String {
        if let qualified = attribute.attributeName.as(MemberTypeSyntax.self),
           let module = qualified.baseType.as(IdentifierTypeSyntax.self) {
            let owner = identifierName(module.name)
            let name = identifierName(qualified.name)
            if owner == "SpecLink" && ["SpecObject", "SpecScope", "Implements"].contains(name) ||
                owner == "Testing" && name == "Test" { return name }
        }
        return attribute.attributeName.trimmedDescription
    }

    private func supportsObject(_ arguments: LabeledExprListSyntax, call: FunctionDeclSyntax) -> Bool {
        guard arguments.first?.label == nil, call.body != nil,
              !call.modifiers.contains(where: { $0.name.text == "static" }) else { return false }
        if arguments.count == 1 { return true }

        // Only index the opt-in shape that instruments the explicit entry declaration.
        func plainName(_ token: TokenSyntax) -> Bool {
            if case .identifier = token.tokenKind { return !token.text.hasPrefix("`") }
            return false
        }
        func plainType(_ type: TypeSyntax) -> Bool {
            guard let name = type.as(IdentifierTypeSyntax.self) else { return false }
            return plainName(name.name) && name.genericArgumentClause == nil
        }
        let parameters = call.signature.parameterClause.parameters
        guard arguments.count == 2, let contract = arguments.last, contract.label?.text == "contract",
              let type = contract.expression.as(MemberAccessExprSyntax.self),
              type.declName.baseName.text == "self", type.declName.argumentNames == nil,
              let rules = type.base?.as(DeclReferenceExprSyntax.self),
              plainName(rules.baseName), rules.argumentNames == nil,
              call.signature.effectSpecifiers == nil, call.genericParameterClause == nil,
              call.genericWhereClause == nil,
              call.modifiers.allSatisfy({ ["private", "fileprivate", "internal", "package", "public"].contains($0.name.text) }),
              parameters.count == 1, let parameter = parameters.first,
              parameter.firstName.text == "_", let name = parameter.secondName, plainName(name),
              name.text != "deps", plainType(parameter.type), parameter.ellipsis == nil,
              parameter.defaultValue == nil,
              let result = call.signature.returnClause?.type.as(IdentifierTypeSyntax.self),
              result.name.text == "Result", let types = result.genericArgumentClause?.arguments,
              types.count == 2 else { return false }
        return types.allSatisfy { argument in
            guard case .type(let type) = argument.argument else { return false }
            return plainType(type)
        }
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        for element in node.attributes {
            guard let attribute = element.as(AttributeSyntax.self),
                  attributeName(attribute) == "SpecObject" else { continue }
            let line = locations.location(for: attribute.positionAfterSkippingLeadingTrivia).line
            let calls = node.memberBlock.members.compactMap { $0.decl.as(FunctionDeclSyntax.self) }
                .filter { $0.name.text == "callAsFunction" }
            guard node.parent?.parent?.parent?.is(SourceFileSyntax.self) == true,
                  calls.count == 1, let call = calls.first,
                  case .argumentList(let args) = attribute.arguments, supportsObject(args, call: call),
                  let name = referenceName(args.first?.expression) else {
                problems.append("\(file):\(line) unsupported @SpecObject or unknown site")
                continue
            }
            let location = locations.location(for: call.funcKeyword.positionAfterSkippingLeadingTrivia)
            let symbol = "\(identifierName(node.name)).callAsFunction"
            let reference = "\(catalog.namespace).\(name)"
            if let owner = catalog.client?.owner, owner.name == name {
                guard args.count == 1, node.genericParameterClause == nil, node.genericWhereClause == nil,
                      node.attributes.count == 1, node.modifiers.allSatisfy({ $0.name.text == "internal" }) else {
                    problems.append("\(file):\(line) expected an internal binding @SpecObject")
                    continue
                }
                ownerCalls.append(call)
                links.append(Link(kind: "binding", reference: reference, symbol: symbol,
                                  path: file, line: location.line, column: location.column, code: owner.code))
            } else if let site = catalog.sites.first(where: { $0.name == name }) {
                links.append(Link(kind: "scope", reference: reference, symbol: symbol,
                                  path: file, line: location.line, column: location.column, code: site.code))
            } else {
                problems.append("\(file):\(line) unsupported @SpecObject or unknown site")
            }
        }
        return .visitChildren
    }

    override func visit(_ attribute: AttributeSyntax) -> SyntaxVisitorContinueKind {
        guard let client = catalog.client, let owner = client.owner,
              let marker = RoleMarker(attribute) else { return .visitChildren }
        let location = locations.location(for: attribute.positionAfterSkippingLeadingTrivia)
        do {
            let role = try marker.check(attribute, catalog: catalog, client: client,
                                           inputMember: owner.inputMember, file: file, locations: locations)
            explicitRoles.append(role)
        } catch {
            problems.append("\(file):\(location.line):\(location.column) \(error)")
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        if node.parent?.parent?.parent?.is(SourceFileSyntax.self) == true {
            topLevelFunctions.append((identifierName(node.name), node))
        }
        let location = locations.location(for: node.funcKeyword.positionAfterSkippingLeadingTrivia)
        let line = location.line
        func link(_ kind: String, _ expression: ExprSyntax?) {
            guard node.parent?.parent?.parent?.is(SourceFileSyntax.self) == true else {
                problems.append("\(file):\(line) only top-level functions are supported")
                return
            }
            guard let name = referenceName(expression) else {
                problems.append("\(file):\(line) expected a direct catalog reference")
                return
            }
            let id = kind == "verifies" ? catalog.obligations.first { $0.name == name }?.code
                                       : catalog.sites.first { $0.name == name }?.code
            guard let code = id else {
                problems.append("\(file):\(line) unknown key or wrong key type: \(name)")
                return
            }
            links.append(Link(kind: kind, reference: "\(catalog.namespace).\(name)",
                              symbol: identifierName(node.name), path: file, line: line,
                              column: location.column, code: code))
        }
        for element in node.attributes {
            guard let attribute = element.as(AttributeSyntax.self),
                  case .argumentList(let arguments) = attribute.arguments else { continue }
            switch attributeName(attribute) {
            case "SpecScope", "Implements":
                guard arguments.count == 1, arguments.first?.label == nil else {
                    problems.append("\(file):\(line) expected one unlabeled site on a function")
                    continue
                }
                link(attributeName(attribute) == "SpecScope" ? "scope" : "implements", arguments.first?.expression)
            case "Test":
                for argument in arguments {
                    guard let call = argument.expression.as(FunctionCallExprSyntax.self) else { continue }
                    if let trait = call.calledExpression.as(MemberAccessExprSyntax.self),
                       trait.declName.baseName.text == "verifies", scenarioLink(call, on: node, at: location) {
                        continue
                    }
                    if call.calledExpression.trimmedDescription == ".verifies" {
                        link("verifies", call.arguments.first?.expression)
                    }
                }
            default: break
            }
        }
        return .visitChildren
    }
}

@main
struct SpecIndex {
    static func main() {
        do { try run() } catch where CommandLine.arguments.dropFirst().first.flatMap(UseReportCommand.init(rawValue:)) != nil {
            FileHandle.standardError.write(Data("spec-index: rejected request or journal\n".utf8))
            exit(1)
        } catch let missing as MissingDecisionEvidence {
            FileHandle.standardError.write(Data("spec-index: \(missing)\n".utf8))
            exit(2)
        } catch {
            FileHandle.standardError.write(Data("spec-index: \(error)\n".utf8))
            exit(1)
        }
    }

    private static func run() throws {
        var arguments = CommandLine.arguments
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        func read(_ index: Int) throws -> Data {
            try Data(contentsOf: URL(fileURLWithPath: arguments[index]))
        }
        if arguments.dropFirst().first == "--route-contracts" {
            guard arguments.count == 5 else {
                throw Catalog.Problem("Usage: spec-index --route-contracts PACKAGE_DESCRIPTION XUNIT COMPILER_DIRECTORY")
            }
            let report = try RouteContractReport(package: read(2), xunit: read(3),
                                                 compiler: URL(fileURLWithPath: arguments[4]))
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
            return
        }
        if let command = arguments.dropFirst().first.flatMap(ClientCommand.init(rawValue:)) {
            return try command.run(arguments, encoder: encoder)
        }
        if let report = arguments.dropFirst().first.flatMap(UseReportCommand.init(rawValue:)) {
            return try report.run(arguments, encoder: encoder)
        }
        if let mode = arguments.dropFirst().first,
           ["--decision", "--verify-selection", "--verify-use"].contains(mode) {
            let firstEvent = mode == "--verify-use" ? 7 : 6
            guard arguments.count >= firstEvent else {
                let plan = firstEvent == 7 ? " plan" : ""
                throw Catalog.Problem("Usage: spec-index \(mode) workspace passport mapping request\(plan) observations...")
            }
            let workspace = URL(fileURLWithPath: arguments[2], isDirectory: true)
            let passport = try read(3), mapping = try read(4), request = try read(5)
            func observations() throws -> [Data] { try arguments.indices.dropFirst(firstEvent).map(read) }
            let result: Data
            if mode == "--verify-use" {
                result = try encoder.encode(SelectionUse.verifyObserved(workspace: workspace, passport: passport,
                    mapping: mapping, request: request, usePlan: read(6), observations: observations))
            } else if mode == "--verify-selection" {
                result = try encoder.encode(SelectionUse.verify(workspace: workspace, passport: passport,
                    mapping: mapping, request: request, observations: observations()))
            } else {
                result = try encoder.encode(SelectionDecision.read(workspace: workspace, passport: passport,
                    mapping: mapping, request: request, observations: observations()))
            }
            print(String(decoding: result, as: UTF8.self))
            return
        }
        if arguments.count == 6, arguments[1] == "--passport" {
            let catalog = try Catalog.read(read(2))
            let report = try CheckedJSON.decode(LocalReport.self, from: read(3))
            let matched = try PassportCheck.validate(report: report, catalog: catalog, passport: read(4))
            try matched.observation.write(to: URL(fileURLWithPath: arguments[5]), options: .atomic)
            print(String(decoding: try encoder.encode(matched.evaluation), as: UTF8.self))
            if !matched.evaluation.matched { throw Catalog.Problem("Observation did not match the passport") }
            return
        }
        if arguments.count == 4, arguments[1] == "--find" {
            let data = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
            let report = try CheckedJSON.decode(LocalReport.self, from: data)
            print(String(decoding: try encoder.encode(report.select(arguments[3])), as: UTF8.self))
            return
        }
        if arguments.count == 5, arguments[1] == "--expect-fixture",
           let expectation = RouteFixtureExpectation(rawValue: arguments[2]) {
            let report = try CheckedJSON.decode(LocalReport.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[3])))
            try expectation.verify(report, xunit: Data(contentsOf: URL(fileURLWithPath: arguments[4])))
            print("Verified \(expectation.rawValue) fixture findings")
            return
        }
        var repository = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        if arguments.count >= 3, arguments[1] == "--root" {
            repository = URL(fileURLWithPath: arguments[2], isDirectory: true)
            arguments.removeSubrange(1...2)
        }
        repository = repository.standardizedFileURL.resolvingSymlinksInPath()
        var xml: Data?
        if arguments.count >= 3, arguments[1] == "--xunit" {
            xml = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
            arguments.removeSubrange(1...2)
        }
        var hits = ""
        if xml != nil, arguments.count >= 3, arguments[1] == "--entries" {
            hits = try String(contentsOfFile: arguments[2], encoding: .utf8)
            arguments.removeSubrange(1...2)
        }
        var packageFiles: [String]?
        if arguments.count >= 3, arguments[1] == "--package-description" {
            let description = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
            packageFiles = try PackageSources.routeFixture(description, repository: repository)
            arguments.removeSubrange(1...2)
        }
        guard packageFiles == nil ? arguments.count >= 3 : arguments.count == 2 else {
            throw Catalog.Problem("Usage: spec-index --emit-flow --help, or spec-index [--root repository] [--xunit results.xml [--entries hits.jsonl]] [--package-description file.json] Catalog.json [file.swift ...]")
        }
        let catalog = try Catalog.read(Data(contentsOf: URL(fileURLWithPath: arguments[1])))
        guard catalog.client == nil else { throw Catalog.Problem("Use --client-snapshot or --client-report") }
        var links: [Link] = []
        let files = try (packageFiles ?? Array(arguments.dropFirst(2))).map { try RepositoryPath.relative($0, to: repository) }
        guard Set(files).count == files.count else { throw Catalog.Problem("Duplicate indexed source paths") }
        for file in files {
            let source = try String(contentsOf: repository.appendingPathComponent(file), encoding: .utf8)
            let tree = Parser.parse(source: source)
            guard !tree.hasError else { throw Catalog.Problem("Syntax error in \(file)") }
            let index = Index(catalog: catalog, file: file, tree: tree)
            index.walk(tree)
            guard index.problems.isEmpty else { throw Catalog.Problem(index.problems.joined(separator: "\n")) }
            links += index.links
        }
        if let xml {
            let report = try LocalReport(catalog: catalog, links: links, xunit: xml, entryLines: hits,
                                         repository: repository)
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
        } else {
            try validateSourceLinks(links, catalog: catalog)
            print(String(decoding: try encoder.encode(links), as: UTF8.self))
        }
    }
}
