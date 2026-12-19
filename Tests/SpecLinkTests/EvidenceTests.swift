import Foundation
import SpecEvidence
import CatalogModel
import Testing

@Test
func reportDoesNotPromoteGapsOrOtherSuites() throws {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Catalog.json")
    let catalog = try Catalog.read(Data(contentsOf: url))
    let link = Link(kind: "verifies", reference: "RouteSpec.firstAvailable", symbol: "sample",
                    path: "Tests/RouteTests/RouteTests.swift", line: 1, code: 31)
    func read(_ content: String) throws -> LocalReport {
        let xml = "<testsuites><testsuite>\(content)</testsuite></testsuites>"
        return try LocalReport(catalog: catalog, links: [link], xunit: Data(xml.utf8))
    }
    func example(_ result: String, suite: String = "RouteTests") -> String {
        "<testcase classname=\"\(suite)\" name=\"sample()\">\(result)</testcase>"
    }
    let success = try read(example(""))
    #expect(success.findings.map(\.status) == [.passed, .missingBinding, .missingBinding])
    #expect(success.find("missing_binding").count == 2)
    #expect(success.admission == "not_evaluated")
    #expect(try read(example("<failure/>")).findings.first?.status == .failed)
    #expect(try read(example("<skipped/>")).findings.first?.status == .skipped)
    #expect(try read(example("") + example("")).findings.first?.status == .ambiguous)
    #expect(try read(example("", suite: "OtherModule")).findings.first?.status == .noResult)
    #expect(throws: Catalog.Problem.self) { try read("<testcase>") }
}

@Test
func staticBindingsAreNotRuntimeHits() throws {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Catalog.json")
    let catalog = try Catalog.read(Data(contentsOf: url))
    let link = Link(kind: "scope", reference: "RouteSpec.selection", symbol: "RouteSelector.callAsFunction",
                    path: "Sources/RouteExample/RouteExample.swift", line: 16, code: 17)
    let xml = Data("<testsuites/>".utf8)
    let withoutHits = try LocalReport(catalog: catalog, links: [link], xunit: xml)
    #expect(withoutHits.entries.isEmpty)
    let withHit = try LocalReport(catalog: catalog, links: [link], xunit: xml,
                                  entryLines: #"{"operation":42,"catalogDigest":"\#(catalog.digest)","site":17}"#)
    #expect(withHit.select("candidate-selection").entries.first?.operation == 42)
    #expect(withHit.select("DEMO-SPEC-0001").findings.map(\.status) == Array(repeating: .missingBinding, count: 3))
    for entry in [#"{"operation":42,"site":17}"#, #"{"operation":42,"site":17,"catalogDigest":"old"}"#] {
        #expect(throws: Catalog.Problem.self) {
            try LocalReport(catalog: catalog, links: [link], xunit: xml, entryLines: entry)
        }
    }
    #expect(throws: Catalog.Problem.self) {
        try LocalReport(catalog: catalog, links: [link], xunit: xml,
                        entryLines: #"{"operation":42,"catalogDigest":"\#(catalog.digest)","site":19}"#)
    }
}

@Test
func passportMatchesTheLocalProbeAndRejectsAnUnpinnedDocument() throws {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Catalog.read(Data(contentsOf: root.appendingPathComponent("Catalog.json")))
    let passport = try Data(contentsOf: root.appendingPathComponent(
        "Examples/Route/passport.json"))
    let link = Link(kind: "scope", reference: "RouteSpec.selection", symbol: "RouteSelector.callAsFunction",
                    path: "Sources/RouteExample/RouteExample.swift", line: 16, code: 17)
    let report = try LocalReport(catalog: catalog, links: [link], xunit: Data("<testsuites/>".utf8),
        entryLines: #"{"operation":42,"catalogDigest":"\#(catalog.digest)","site":17,"event":"test-1","timeMS":1700000000000}"#)
    let match = try PassportCheck.validate(report: report, catalog: catalog, passport: passport)
    #expect(match.evaluation.verdict.rawValue == "matched_untrusted")
    #expect(match.evaluation.issues.isEmpty)
    #expect(throws: Catalog.Problem.self) {
        try PassportCheck.validate(report: report, catalog: catalog, passport: passport + Data([10]))
    }
    let staleBytes = try JSONEncoder().encode(report)
    let staleString = String(decoding: staleBytes, as: UTF8.self)
        .replacingOccurrences(of: catalog.digest, with: "another-snapshot")
    let stale = try JSONDecoder().decode(LocalReport.self, from: Data(staleString.utf8))
    #expect(throws: Catalog.Problem.self) {
        try PassportCheck.validate(report: stale, catalog: catalog, passport: passport)
    }
}
