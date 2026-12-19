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
    var problems: [String] = []

    init(catalog: Catalog, file: String, tree: SourceFileSyntax) {
        self.catalog = catalog
        self.file = file
        self.locations = SourceLocationConverter(fileName: file, tree: tree)
        super.init(viewMode: .sourceAccurate)
    }

    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
        for element in node.attributes {
            guard let attribute = element.as(AttributeSyntax.self),
                  attribute.attributeName.trimmedDescription == "SpecObject" else { continue }
            let line = locations.location(for: attribute.positionAfterSkippingLeadingTrivia).line
            let calls = node.memberBlock.members.compactMap { $0.decl.as(FunctionDeclSyntax.self) }
                .filter { $0.name.text == "callAsFunction" }
            guard node.parent?.parent?.parent?.is(SourceFileSyntax.self) == true,
                  calls.count == 1, let call = calls.first,
                  case .argumentList(let args) = attribute.arguments, args.count == 1,
                  let ref = args.first?.expression.as(MemberAccessExprSyntax.self),
                  ref.base?.trimmedDescription == catalog.namespace,
                  let site = catalog.sites.first(where: { $0.name == ref.declName.baseName.text }) else {
                problems.append("\(file):\(line) unsupported @SpecObject or unknown site")
                continue
            }
            let callLine = locations.location(for: call.funcKeyword.positionAfterSkippingLeadingTrivia).line
            links.append(Link(kind: "scope", reference: "\(catalog.namespace).\(site.name)",
                              symbol: "\(node.name.text).callAsFunction",
                              path: file, line: callLine, code: site.code))
        }
        return .visitChildren
    }

    override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
        let line = locations.location(for: node.positionAfterSkippingLeadingTrivia).line
        func link(_ kind: String, _ expression: ExprSyntax?) {
            guard node.parent?.parent?.parent?.is(SourceFileSyntax.self) == true else {
                problems.append("\(file):\(line) only top-level functions are supported")
                return
            }
            guard let ref = expression?.as(MemberAccessExprSyntax.self),
                  ref.base?.trimmedDescription == catalog.namespace else {
                problems.append("\(file):\(line) expected a direct catalog reference")
                return
            }
            let name = ref.declName.baseName.text
            let id = kind == "verifies" ? catalog.obligations.first { $0.name == name }?.code
                                       : catalog.sites.first { $0.name == name }?.code
            guard let code = id else {
                problems.append("\(file):\(line) unknown key or wrong key type: \(name)")
                return
            }
            links.append(Link(kind: kind, reference: "\(catalog.namespace).\(name)",
                              symbol: node.name.text, path: file, line: line, code: code))
        }
        for element in node.attributes {
            guard let attribute = element.as(AttributeSyntax.self),
                  case .argumentList(let arguments) = attribute.arguments else { continue }
            switch attribute.attributeName.trimmedDescription {
            case "SpecScope": link("scope", arguments.first?.expression)
            case "Implements": link("implements", arguments.first?.expression)
            case "Test":
                for argument in arguments {
                    if let call = argument.expression.as(FunctionCallExprSyntax.self),
                       call.calledExpression.trimmedDescription == ".verifies" {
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
        do { try run() } catch {
            FileHandle.standardError.write(Data("spec-index: \(error)\n".utf8))
            exit(1)
        }
    }

    private static func run() throws {
        var arguments = CommandLine.arguments
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        if arguments.count == 6, arguments[1] == "--passport" {
            func read(_ index: Int) throws -> Data {
                try Data(contentsOf: URL(fileURLWithPath: arguments[index]))
            }
            let catalog = try Catalog.read(read(2))
            let report = try JSONDecoder().decode(LocalReport.self, from: read(3))
            let matched = try PassportCheck.validate(report: report, catalog: catalog, passport: read(4))
            try matched.observation.write(to: URL(fileURLWithPath: arguments[5]), options: .atomic)
            print(String(decoding: try encoder.encode(matched.evaluation), as: UTF8.self))
            if !matched.evaluation.matched { throw Catalog.Problem("Observation did not match the passport") }
            return
        }
        if arguments.count == 4, arguments[1] == "--find" {
            let data = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
            let report = try JSONDecoder().decode(LocalReport.self, from: data)
            print(String(decoding: try encoder.encode(report.select(arguments[3])), as: UTF8.self))
            return
        }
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
        guard arguments.count >= 3 else { throw Catalog.Problem("Usage: spec-index [--xunit results.xml [--entries hits.jsonl]] Catalog.json file.swift ...") }
        let catalog = try Catalog.read(Data(contentsOf: URL(fileURLWithPath: arguments[1])))
        var links: [Link] = []
        for file in arguments.dropFirst(2) {
            let source = try String(contentsOfFile: file, encoding: .utf8)
            let tree = Parser.parse(source: source)
            guard !tree.hasError else { throw Catalog.Problem("Syntax error in \(file)") }
            let index = Index(catalog: catalog, file: file, tree: tree)
            index.walk(tree)
            guard index.problems.isEmpty else { throw Catalog.Problem(index.problems.joined(separator: "\n")) }
            links += index.links
        }
        if let xml {
            let report = try LocalReport(catalog: catalog, links: links, xunit: xml, entryLines: hits)
            print(String(decoding: try encoder.encode(report), as: UTF8.self))
        } else {
            try validateSourceLinks(links, catalog: catalog)
            print(String(decoding: try encoder.encode(links), as: UTF8.self))
        }
    }
}
