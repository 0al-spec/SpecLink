import CatalogModel
import Foundation
import SpecEvidence
import Testing

private struct Client {
    let root: URL
    var passport, plan, mapping, snapshot: Data

    init() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Examples/Lane")
        self.root = root
        func input(_ name: String) throws -> Data { try Data(contentsOf: root.appendingPathComponent(name)) }
        passport = try input("passport.json")
        plan = try input("plan.json")
        mapping = try input("mapping.json")
        snapshot = try input("Catalog.json")
    }

    func project() throws -> Data { try CatalogProjection.local(passport: passport, plan: plan, mapping: mapping) }
}

@Test
func localProjectionGeneratesThreeTypedRolesAndNoInventedNode() throws {
    let input = try Client()
    let bytes = try input.project()
    #expect(bytes == input.snapshot)
    try CatalogProjection.verify(input.snapshot, against: bytes)
    let catalog = try Catalog.read(bytes)
    let client = try #require(catalog.client)
    #expect(catalog.contract == nil && catalog.mode == "passport_local")
    #expect(client.roles.map(\.element) == ["choose", "bind", "show"])
    #expect(client.planDigest == Catalog.sha256(input.plan))
    #expect(client.mappingDigest == Catalog.sha256(input.mapping))
    #expect(catalog.ports.map(\.capability) == ["pass.read"])
    for name in ["Choice", "Argument", "Result"] {
        #expect(catalog.generatedSource.contains("SpecRole<DecisionPoint.\(name)>"))
    }
    #expect(throws: (any Error).self) {
        try CatalogProjection.generate(workspace: input.root, passport: input.passport, mapping: input.mapping)
    }
}

@Test(arguments: [("client.binding", "other"), ("client.revision", "other"), ("client.consumer.field", "missing"),
                  ("client.profile", "unrelated_v1"), ("criterion", "other"), ("client.inputLink", "wrong"),
                  ("client.output.element", "choose"), ("client.testModule", "LaneKit")])
func localProjectionRejectsUnresolvedSelection(_ path: String, _ value: String) throws {
    var input = try Client()
    input.mapping = try changing(input.mapping, path, to: value)
    #expect(throws: (any Error).self) { try input.project() }
}

@Test
func localScopeCannotSilentlyDropARequiredContractOrPort() throws {
    var input = try Client()
    let mapping = try #require(JSONSerialization.jsonObject(with: input.mapping) as? [String: Any])
    var external = mapping
    external["contract"] = "specgraph"
    input.mapping = try JSONSerialization.data(withJSONObject: external)
    #expect(throws: Catalog.Problem.self) { try input.project() }
    input.mapping = try changing(try Client().mapping, "client.requires", to: [])
    #expect(throws: Catalog.Problem.self) { try input.project() }
    input = try Client()
    input.passport.append(10)
    #expect(throws: Catalog.Problem.self) { try input.project() }
    input = try Client()
    input.plan.append(10)
    #expect(throws: Catalog.Problem.self) { try input.project() }
    input = try Client()
    input.mapping.append(10)
    #expect(throws: Catalog.Problem.self) { try CatalogProjection.verify(input.snapshot, against: input.project()) }
}

@Test
func clientFindingsAreScopedToOneTestModuleAndObligation() throws {
    let fixture = try Client()
    let catalog = try Catalog.read(fixture.snapshot)
    let implementation = Link(kind: "scope", reference: "LaneSpec.choose", symbol: "ChooseLane.callAsFunction",
                              path: "Sources/LaneKit/Lane.swift", line: 9, code: 11)
    let test = Link(kind: "verifies", reference: "LaneSpec.validPass", symbol: "directsValidPass",
                    path: "Tests/LaneChecks/LaneTests.swift", line: 10, code: 21)
    func results(_ outcome: String, suite: String = "LaneChecks") throws -> [CheckState] {
        let xml = "<testsuite><testcase classname=\"\(suite)\" name=\"directsValidPass()\">\(outcome)</testcase></testsuite>"
        return try ClientTestReport(catalog: catalog, links: [implementation, test],
                                    sourceDigest: Catalog.sha256(Data()), xunit: Data(xml.utf8)).findings.map(\.status)
    }
    #expect(try results("") == [.passed, .missingBinding])
    #expect(try results("<failure/>") == [.failed, .missingBinding])
    #expect(try results("<skipped/>") == [.skipped, .missingBinding])
    #expect(try results("", suite: "RouteTests") == [.noResult, .missingBinding])
    #expect(throws: Catalog.Problem.self) { try LocalReport(catalog: catalog, links: [], xunit: Data()) }
}
