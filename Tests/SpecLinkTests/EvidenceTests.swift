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
    for xml in ["<not-xunit>\(example(""))</not-xunit>", "<testsuites>\(example(""))</testsuites>"] {
        #expect(throws: Catalog.Problem.self) { try LocalReport(catalog: catalog, links: [link], xunit: Data(xml.utf8)) }
    }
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
                                  entryLines: #"{"operation":42,"catalogDigest":"\#(catalog.digest)","site":17,"source":{"path":"Sources/RouteExample/RouteExample.swift","symbol":"RouteSelector.callAsFunction","line":16,"column":1}}"#)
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
    let source = #"{"path":"Sources/RouteExample/RouteExample.swift","symbol":"RouteSelector.callAsFunction","line":16,"column":1}"#
    for wrong in [source.replacingOccurrences(of: "RouteExample.swift", with: "Other.swift"),
                  source.replacingOccurrences(of: "RouteSelector.callAsFunction", with: "AnotherSelector.callAsFunction"),
                  source.replacingOccurrences(of: #""line":16"#, with: #""line":17"#),
                  source.replacingOccurrences(of: #""column":1"#, with: #""column":2"#), "null"] {
        #expect(throws: Catalog.Problem.self) {
            try LocalReport(catalog: catalog, links: [link], xunit: xml,
                            entryLines: #"{"operation":42,"catalogDigest":"\#(catalog.digest)","site":17,"source":\#(wrong)}"#)
        }
    }
    #expect(throws: Catalog.Problem.self) {
        try LocalReport(catalog: catalog, links: [link, link], xunit: xml)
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
        entryLines: #"{"operation":42,"catalogDigest":"\#(catalog.digest)","site":17,"event":"test-1","timeMS":1700000000000,"source":{"path":"Sources/RouteExample/RouteExample.swift","symbol":"RouteSelector.callAsFunction","line":16,"column":1}}"#)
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

    var object = try #require(JSONSerialization.jsonObject(with: staleBytes) as? [String: Any])
    var entries = try #require(object["entries"] as? [[String: Any]])
    var source = try #require(entries[0]["source"] as? [String: Any])
    source["column"] = 2
    entries[0]["source"] = source
    object["entries"] = entries
    let wrong = try CheckedJSON.decode(LocalReport.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(throws: Catalog.Problem.self) {
        try PassportCheck.validate(report: wrong, catalog: catalog, passport: passport)
    }
}

@Test
func fixtureCheckRequiresTheExpectedFilteredTest() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Catalog.json")
    let catalog = try Catalog.read(Data(contentsOf: url))
    let links = [
        Link(kind: "verifies", reference: "RouteSpec.firstAvailable", symbol: "picksFirstAvailable",
             path: "Tests/RouteTests/RouteTests.swift", line: 5, code: 31),
        Link(kind: "verifies", reference: "RouteSpec.noPath", symbol: "returnsNoPath",
             path: "Tests/RouteTests/Scenarios/NoPathTests.swift", line: 5, code: 32)
    ]
    let first = #"<testcase classname="RouteTests" name="picksFirstAvailable()"/>"#
    let second = #"<testcase classname="RouteTests" name="returnsNoPath()"/>"#
    func report(_ cases: String) throws -> (LocalReport, Data) {
        let data = Data("<testsuites><testsuite>\(cases)</testsuite></testsuites>".utf8)
        return (try LocalReport(catalog: catalog, links: links, xunit: data), data)
    }
    let (full, fullXML) = try report(first + second)
    try RouteFixtureExpectation.full.verify(full, xunit: fullXML)
    let (filtered, filteredXML) = try report(first)
    try RouteFixtureExpectation.filtered.verify(filtered, xunit: filteredXML)
    let (empty, emptyXML) = try report("")
    #expect(throws: Catalog.Problem.self) { try RouteFixtureExpectation.filtered.verify(empty, xunit: emptyXML) }
    #expect(throws: Catalog.Problem.self) { try RouteFixtureExpectation.filtered.verify(filtered, xunit: fullXML) }
}
