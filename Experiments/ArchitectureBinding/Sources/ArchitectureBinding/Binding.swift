import CatalogModel
import Foundation
import Hypercode

struct Pin: Codable, Equatable {
    let path, sha256: String

    func read(in root: URL, suffix: String) throws -> String {
        guard path.hasSuffix("." + suffix), RepositoryPath.isCanonical(path),
              try RepositoryPath.relative(path, to: root) == path else {
            throw Catalog.Problem("invalid \(suffix) path")
        }
        let data = try Data(contentsOf: root.appendingPathComponent(path))
        guard Catalog.sha256(data) == sha256 else { throw Catalog.Problem("stale \(suffix)") }
        guard let source = String(data: data, encoding: .utf8) else {
            throw Catalog.Problem("expected UTF-8 \(suffix)")
        }
        return source
    }
}

struct Binding: Codable, Equatable {
    let selector: String
    let hc, hcs, swift: Pin

    struct Report: Encodable {
        let kind = "static_binding"
        let admission = "not_evaluated"
        let hypercodeRevision = "7d23efdc9976226a21e1fc301730940d62097607"
        let context: [String: String]
        let address: Binding
        let element: Element
        let declaration: Declaration
    }

    func check(in root: URL) throws -> Report {
        let tree = try hc.read(in: root, suffix: "hc")
        let sheet = try hcs.read(in: root, suffix: "hcs")
        let source = try swift.read(in: root, suffix: "swift")
        let context: ResolutionContext = [:]
        let element = try resolve(tree: tree, sheet: sheet, context: context)
        guard element.source == swift.path else { throw Catalog.Problem("source mismatch") }
        let declaration = try Declaration.locate(element.symbol, in: source, path: swift.path)
        return Report(context: context, address: self, element: element, declaration: declaration)
    }

    private func resolve(tree: String, sheet: String, context: ResolutionContext) throws -> Element {
        let reader = CascadeSheetReader()
        let query = try reader.parseSelector(fromString: selector)
        guard query.description == selector else { throw Catalog.Problem("noncanonical selector") }
        let commands = try Hypercode.Parser(source: tree).parse()
        let cascade = try reader.read(sheet)
        let validator = Validator()
        func rejectErrors(_ diagnostics: [Diagnostic]) throws {
            if let error = diagnostics.first(where: { $0.severity == .error }) {
                throw Catalog.Problem(error.code + " " + error.message)
            }
        }
        try rejectErrors(validator.validate(commands))
        try rejectErrors(validator.validate(cascade, against: commands))
        let resolved = Resolver(sheet: cascade, context: context).resolve(commands)
        try rejectErrors(ContractValueValidator().validate(
            resolved: resolved, commands: commands, contracts: cascade.contracts
        ))

        let spec = selectorSpec(query)
        var matches: [([Command], ResolvedNode)] = []
        func walk(_ nodes: [Command], _ values: [ResolvedNode], parents: [Command]) {
            for (node, value) in zip(nodes, values) {
                let path = parents + [node]
                if spec.isSatisfiedBy(NodeContext(node: node, ancestors: parents)) {
                    matches.append((path, value))
                }
                walk(node.children, value.children, parents: path)
            }
        }
        walk(commands, resolved, parents: [])
        guard let (path, node) = matches.first else { throw Catalog.Problem("missing node") }
        guard matches.count == 1 else { throw Catalog.Problem("ambiguous node") }
        guard case let .string(source)? = node.properties["source"]?.value.kind, !source.isEmpty else {
            throw Catalog.Problem("missing source")
        }
        guard case let .string(symbol)? = node.properties["symbol"]?.value.kind, !symbol.isEmpty else {
            throw Catalog.Problem("missing symbol")
        }
        return Element(path: path.map(Element.Segment.init), source: source, symbol: symbol)
    }
}

struct Element: Encodable, Equatable {
    struct Segment: Encodable, Equatable {
        let name: String
        let id: String?
        let line: Int

        init(_ command: Command) {
            name = command.type
            id = command.id
            line = command.line
        }
    }
    let path: [Segment]
    let source, symbol: String
}
