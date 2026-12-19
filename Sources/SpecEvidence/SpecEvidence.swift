import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
import CatalogModel

public struct Link: Codable, Sendable {
    public let kind, reference, symbol, path: String
    public let line: Int
    public let code: UInt32
    public init(kind: String, reference: String, symbol: String, path: String, line: Int, code: UInt32) {
        self.kind = kind
        self.reference = reference
        self.symbol = symbol
        self.path = path
        self.line = line
        self.code = code
    }
}

/// Compare the repository-relative Swift path and syntactic symbol only.
/// The revision is a passport declaration until resolved against a checkout.
public func validateSourceLinks(_ links: [Link], catalog: Catalog) throws {
    let site = catalog.sites[0]
    for link in links where link.kind == "scope" || link.kind == "implements" {
        guard link.code == site.code, link.reference == "\(catalog.namespace).\(site.name)",
              link.path == site.anchor.path, link.symbol == site.anchor.symbol else {
            throw Catalog.Problem("site.anchor mismatch at \(link.path):\(link.line) \(link.symbol)")
        }
    }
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
}

public struct ReportIdentity: Codable, Equatable, Sendable {
    public let catalogDigest, binding: String
    public let anchor: Catalog.Anchor
    public let contract: Catalog.Contract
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

    public init(catalog: Catalog, links: [Link], xunit: Data, entryLines: String = "") throws {
        struct RawHit: Decodable {
            let operation: UInt64
            let site: UInt32
            let catalogDigest: String?
            let event: String?
            let timeMS: Int64?
        }
        try validateSourceLinks(links, catalog: catalog)
        entries = try entryLines.split(separator: "\n").map { line in
            let hit = try JSONDecoder().decode(RawHit.self, from: Data(line.utf8))
            guard hit.catalogDigest == catalog.digest else {
                throw Catalog.Problem("entry.catalogDigest missing or stale")
            }
            guard let site = catalog.sites.first(where: { $0.code == hit.site }),
                  links.filter({ $0.kind == "scope" && $0.code == hit.site &&
                      $0.reference == "\(catalog.namespace).\(site.name)" }).count == 1 else {
                throw Catalog.Problem("Unmapped or ambiguous local probe site")
            }
            return LocalEntry(operation: hit.operation, site: hit.site, event: hit.event, timeMS: hit.timeMS,
                              reference: "\(catalog.namespace).\(site.name)",
                              element: site.element, probe: site.probe, criteria: site.criteria)
        }
        mode = "local_pinned"
        identity = ReportIdentity(catalog)
        node = catalog.contract.node
        admission = "not_evaluated"
        self.links = links
        let cases = try XUnitReader.read(xunit)
        findings = catalog.obligations.map { obligation in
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
            // Only the non-parameterized functions of this package's RouteTests fixture.
            let key = "RouteTests." + match.symbol + "()"
            let outcomes = cases[key, default: []]
            guard !outcomes.isEmpty else { return finding(.noResult, key) }
            guard outcomes.count == 1 else { return finding(.ambiguous, key) }
            return finding(outcomes[0], key)
        }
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

// Intentionally limited to trusted local XML generated by swift test in this run.
private final class XUnitReader: NSObject, XMLParserDelegate {
    private var key: String?
    private var status: CheckState = .passed
    private var cases: [String: [CheckState]] = [:]
    private var invalid = false

    static func read(_ bytes: Data) throws -> [String: [CheckState]] {
        let reader = XUnitReader()
        let parser = XMLParser(data: bytes)
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        guard parser.parse(), !reader.invalid else { throw Catalog.Problem("Invalid local xUnit report") }
        return reader.cases
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
        switch elementName {
        case "testcase":
            guard key == nil, let suite = a["classname"], let test = a["name"] else {
                invalid = true
                return
            }
            key = suite + "." + test
            status = .passed
        case "error", "failure": status = .failed
        case "skipped": if status != .failed { status = .skipped }
        default: if key != nil { invalid = true }
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName: String?) {
        if elementName == "testcase", let key {
            cases[key, default: []].append(status)
            self.key = nil
        }
    }
}
