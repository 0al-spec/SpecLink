import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import CatalogModel
import SpecLink

public struct Link: Codable, Sendable {
    public let kind, reference, symbol, path: String
    public let line, column: Int
    public let code: UInt32
    public init(kind: String, reference: String, symbol: String, path: String,
                line: Int, column: Int = 1, code: UInt32) {
        self.kind = kind
        self.reference = reference
        self.symbol = symbol
        self.path = path
        self.line = line
        self.column = column
        self.code = code
    }

    var source: ProbeSource { .init(path: path, symbol: symbol, line: line, column: column) }
}

/// Compare the repository-relative Swift path and syntactic symbol only.
/// The revision is a passport declaration until resolved against a checkout.
public func validateSourceLinks(_ links: [Link], catalog: Catalog) throws {
    let site = catalog.sites[0]
    let implementation = links.filter { $0.kind == "scope" || $0.kind == "implements" }
    for link in implementation {
        guard link.code == site.code, link.reference == "\(catalog.namespace).\(site.name)",
              link.path == site.anchor.path, link.symbol == site.anchor.symbol,
              link.line > 0, link.column > 0 else {
            throw Catalog.Problem("site.anchor mismatch at \(link.path):\(link.line) \(link.symbol)")
        }
    }
    let owners = links.filter { $0.kind == "binding" }
    if let owner = catalog.client?.owner {
        guard owners.count == 1, let link = owners.first,
              link.code == owner.code, link.reference == "\(catalog.namespace).\(owner.name)",
              link.path == owner.anchor.path, link.symbol == owner.anchor.symbol,
              link.line > 0, link.column > 0 else {
            throw Catalog.Problem("Missing, ambiguous or mismatched Swift binding owner \(owner.anchor.symbol)")
        }
    } else if !owners.isEmpty {
        throw Catalog.Problem("Unexpected Swift binding owner")
    }
    guard implementation.count <= 1 else { throw Catalog.Problem("Ambiguous Swift source binding") }
}

public enum CheckState: String, Codable, Sendable {
    case passed, failed, skipped, ambiguous
    case missingBinding = "missing_binding"
    case noResult = "no_result"
}

public struct Finding: Codable, Sendable {
    public let criterion, obligation: String
    public let test: String?
    public let status: CheckState
}

public struct LocalEntry: Codable, Sendable {
    public let operation: UInt64
    public let site: UInt32
    public let event: String?
    public let timeMS: Int64?
    public let reference, element, probe: String
    public let criteria: [String]
    public let source: ProbeSource
}

public struct ReportIdentity: Codable, Equatable, Sendable {
    public let catalogDigest, binding: String
    public let anchor: Catalog.Anchor
    public let contract: Catalog.Contract?
    public let passport: Catalog.Passport

    init(_ catalog: Catalog) {
        catalogDigest = catalog.digest
        binding = catalog.sites[0].binding
        anchor = catalog.sites[0].anchor
        contract = catalog.contract
        passport = catalog.passport
    }
}

public struct Selection: Codable, Sendable {
    public let node, mode, admission: String
    public let identity: ReportIdentity
    public let links: [Link]
    public let findings: [Finding]
    public let entries: [LocalEntry]
}

/// Local diagnostic projection. The snapshot identifies inputs, never admission.
public struct LocalReport: Codable, Sendable {
    public let mode, node, admission: String
    public let identity: ReportIdentity
    public let links: [Link]
    public let findings: [Finding]

    public let entries: [LocalEntry]

    public init(catalog: Catalog, links: [Link], xunit: Data, entryLines: String = "",
                repository: URL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)) throws {
        struct RawHit: Decodable {
            let operation: UInt64
            let site: UInt32
            let catalogDigest: String?
            let event: String?
            let timeMS: Int64?
            let source: ProbeSource?
        }
        try validateSourceLinks(links, catalog: catalog)
        entries = try entryLines.split(separator: "\n").map { line in
            let hit = try CheckedJSON.decode(RawHit.self, from: Data(line.utf8))
            guard hit.catalogDigest == catalog.digest else {
                throw Catalog.Problem("entry.catalogDigest missing or stale")
            }
            guard let site = catalog.sites.first(where: { $0.code == hit.site }),
                  let scope = links.first(where: { $0.kind == "scope" && $0.code == hit.site &&
                      $0.reference == "\(catalog.namespace).\(site.name)" }) else {
                throw Catalog.Problem("Unmapped or ambiguous local probe site")
            }
            guard let emitted = hit.source else { throw Catalog.Problem("entry.source missing") }
            let source = try ProbeSource(path: RepositoryPath.relative(emitted.path, to: repository),
                                         symbol: emitted.symbol,
                                         line: emitted.line, column: emitted.column)
            guard source == scope.source else {
                throw Catalog.Problem("entry.source does not identify the indexed Swift declaration")
            }
            return LocalEntry(operation: hit.operation, site: hit.site, event: hit.event, timeMS: hit.timeMS,
                              reference: "\(catalog.namespace).\(site.name)",
                              element: site.element, probe: site.probe, criteria: site.criteria, source: source)
        }
        mode = "local_pinned"
        identity = ReportIdentity(catalog)
        guard let contract = catalog.contract else { throw Catalog.Problem("Use the client test reader for a local criterion") }
        node = contract.node
        admission = "not_evaluated"
        self.links = links
        findings = try testFindings(catalog: catalog, links: links, xunit: xunit, module: "RouteTests")
    }

    public func select(_ term: String) -> Selection {
        let tests = find(term)
        let hits = entries.filter {
            [node, $0.reference, $0.element, $0.probe].contains(term) || $0.criteria.contains(term)
        }
        let references = Set(tests.map(\.obligation) + hits.map(\.reference))
        let matchingLinks = links.filter {
            [node, $0.symbol, $0.reference].contains(term) || references.contains($0.reference)
        }
        return Selection(node: node, mode: mode, admission: admission, identity: identity,
                         links: matchingLinks, findings: tests, entries: hits)
    }

    public func find(_ term: String) -> [Finding] {
        findings.filter { row in
            [node, row.criterion, row.obligation, row.test ?? "", row.status.rawValue].contains(term)
        }
    }
}

/// The CI demonstration exercises two different test selections. Its expected
/// gaps remain visible in a successful report; a missing filtered test is an
/// error in that specific demonstration.
public enum RouteFixtureExpectation: String, Sendable {
    case full, filtered

    public func verify(_ report: LocalReport, xunit: Data) throws {
        let expected: [String: CheckState] = [
            "RouteSpec.firstAvailable": .passed,
            "RouteSpec.noPath": self == .full ? .passed : .noResult,
            "RouteSpec.unchangedWorld": .missingBinding
        ]
        guard report.findings.count == expected.count,
              Set(report.findings.map(\.obligation)) == Set(expected.keys),
              report.findings.allSatisfy({ expected[$0.obligation] == $0.status }) else {
            throw Catalog.Problem("Unexpected \(rawValue) fixture findings")
        }
        if self == .filtered {
            let cases = try XUnitReader.read(xunit)
            guard cases == ["RouteTests.picksFirstAvailable()": [.passed]] else {
                throw Catalog.Problem("Expected exactly the passing picksFirstAvailable() test")
            }
        }
    }
}

// Intentionally limited to trusted local XML generated by swift test in this run.
private final class XUnitReader: NSObject, XMLParserDelegate {
    private var key: String?
    private var status: CheckState = .passed
    private var cases: [String: [CheckState]] = [:]
    private var invalid = false
    private var elements: [String] = []
    private var sawRoot = false

    static func read(_ bytes: Data) throws -> [String: [CheckState]] {
        let reader = XUnitReader()
        let parser = XMLParser(data: bytes)
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        guard parser.parse(), !reader.invalid, reader.sawRoot, reader.elements.isEmpty else {
            throw Catalog.Problem("Invalid local xUnit report")
        }
        return reader.cases
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
        let parent = elements.last
        elements.append(elementName)
        switch (parent, elementName) {
        case (nil, "testsuites"), (nil, "testsuite"):
            if sawRoot { invalid = true }
            sawRoot = true
        case ("testsuites", "testsuite"), ("testsuite", "testsuite"):
            break
        case ("testsuite", "testcase"):
            guard key == nil, let suite = a["classname"], let test = a["name"] else {
                invalid = true
                return
            }
            key = suite + "." + test
            status = .passed
        case ("testcase", "error"), ("testcase", "failure"): status = .failed
        case ("testcase", "skipped"): if status != .failed { status = .skipped }
        default: invalid = true
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName: String?) {
        guard elements.popLast() == elementName else { invalid = true; return }
        if elementName == "testcase", let key {
            cases[key, default: []].append(status)
            self.key = nil
        }
    }
}

/// One top-level Swift Testing function per selected obligation.
package func testFindings(catalog: Catalog, links: [Link], xunit: Data, module: String) throws -> [Finding] {
    let cases = try XUnitReader.read(xunit)
    return catalog.obligations.map { obligation in
        let matches = links.filter {
            $0.kind == "verifies" && $0.code == obligation.code &&
                $0.reference == "\(catalog.namespace).\(obligation.name)"
        }
        func finding(_ state: CheckState, _ test: String? = nil) -> Finding {
            Finding(criterion: obligation.criterion,
                    obligation: "\(catalog.namespace).\(obligation.name)", test: test, status: state)
        }
        guard let match = matches.first else { return finding(.missingBinding) }
        guard matches.count == 1 else { return finding(.ambiguous) }
        let key = module + "." + match.symbol + "()"
        let outcomes = cases[key, default: []]
        guard !outcomes.isEmpty else { return finding(.noResult, key) }
        guard outcomes.count == 1 else { return finding(.ambiguous, key) }
        return finding(outcomes[0], key)
    }
}
