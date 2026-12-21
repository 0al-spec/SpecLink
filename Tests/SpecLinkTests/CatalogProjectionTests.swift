import CatalogModel
import Foundation
import SpecEvidence
import Testing

private typealias Object = [String: Any]

private func edit(_ bytes: Data, _ change: (inout Object) throws -> Void) throws -> Data {
    var object = try #require(JSONSerialization.jsonObject(with: bytes) as? Object)
    try change(&object)
    return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
}

private func editFirst(_ object: inout Object, _ key: String, _ change: (inout Object) throws -> Void) throws {
    var items = try #require(object[key] as? [Object])
    try #require(!items.isEmpty)
    try change(&items[0])
    object[key] = items
}

private struct Fixture {
    let workspace: URL
    let passport, mapping, catalog: Data

    init() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let route = root.appendingPathComponent("Examples/Route")
        workspace = route.appendingPathComponent("Workspace")
        passport = try Data(contentsOf: route.appendingPathComponent("passport.json"))
        mapping = try Data(contentsOf: route.appendingPathComponent("mapping.json"))
        catalog = try Data(contentsOf: root.appendingPathComponent("Catalog.json"))
    }

    func project(passport: Data? = nil, mapping: Data? = nil) throws -> Data {
        try CatalogProjection.generate(workspace: workspace, passport: passport ?? self.passport,
                                       mapping: mapping ?? self.mapping)
    }

    func withNode(_ mutate: (String) -> String, repin: Bool = true) throws -> Data {
        let manager = FileManager.default
        let base = ProcessInfo.processInfo.environment["TMPDIR"].map { URL(fileURLWithPath: $0) }
            ?? manager.temporaryDirectory
        let copy = base.appendingPathComponent(UUID().uuidString)
        try manager.copyItem(at: workspace, to: copy)
        defer { try? manager.removeItem(at: copy) }
        let node = copy.appendingPathComponent("specs/nodes/DEMO-SPEC-0001.yaml")
        let old = try Data(contentsOf: node)
        let new = Data(mutate(String(decoding: old, as: UTF8.self)).utf8)
        try #require(new != old)
        try new.write(to: node)
        let updated = String(decoding: passport, as: UTF8.self)
            .replacingOccurrences(of: Catalog.sha256(old), with: Catalog.sha256(new))
        return try CatalogProjection.generate(workspace: copy,
            passport: repin ? Data(updated.utf8) : passport, mapping: mapping)
    }
}

@Test
func regeneratePinnedSnapshot() throws {
    let input = try Fixture()
    let projected = try input.project()
    #expect(projected == input.catalog)
    try CatalogProjection.verify(input.catalog, against: projected)
    let model = try Catalog.read(projected)
    #expect(model.passport.digest == Catalog.sha256(input.passport))
    #expect(model.generatedSource.contains(Catalog.sha256(projected)))
    #expect(model.generatedSource.contains("any `RoadReading`"))
    #expect(model.sites[0].binding == "selection-binding")
    #expect(model.sites[0].probe == "demo.route.entry")
    #expect(model.sites[0].anchor.symbol == "RouteSelector.callAsFunction")
}

@Test(arguments: ["workspace", "scenario", "revision", "binding"])
func rejectDriftAtBothVerificationBoundaries(_ key: String) throws {
    let input = try Fixture()
    let changed = try edit(input.catalog) { object in
        if key == "binding" {
            try editFirst(&object, "sites") { $0[key] = "another-binding" }
        } else {
            var contract = try #require(object["contract"] as? Object)
            contract[key] = key == "revision" ? Catalog.sha256(Data()) : "another-value"
            object["contract"] = contract
        }
    }
    let model = try Catalog.read(changed)
    #expect(model.sites[0].code == 17)
    #expect(throws: Catalog.Problem.self) {
        try CatalogProjection.verify(changed, against: input.project())
    }

    // Even a newly recorded event under a changed catalog must match the actual passport.
    let link = Link(kind: "scope", reference: "RouteSpec.selection", symbol: "RouteSelector.callAsFunction",
                    path: "Sources/RouteExample/RouteExample.swift", line: 28, code: 17)
    let entry = #"{"operation":42,"site":17,"catalogDigest":"\#(model.digest)","event":"test","timeMS":1700000000000,"source":{"path":"Sources/RouteExample/RouteExample.swift","symbol":"RouteSelector.callAsFunction","line":28,"column":1}}"#
    let report = try LocalReport(catalog: model, links: [link], xunit: Data("<testsuites/>".utf8), entryLines: entry)
    #expect(throws: Catalog.Problem.self) {
        try PassportCheck.validate(report: report, catalog: model, passport: input.passport)
    }
}

@Test
func enforceTheDeclaredSwiftAnchorEvenWithTheRightSiteCode() throws {
    let input = try Fixture()
    let model = try Catalog.read(input.catalog)
    let anchor = model.sites[0].anchor
    for (path, symbol) in [(anchor.path, "wrongMethod"), ("Sources/Other.swift", anchor.symbol)] {
        let wrong = Link(kind: "scope", reference: "RouteSpec.selection", symbol: symbol,
                         path: path, line: 1, code: 17)
        #expect(throws: Catalog.Problem.self) {
            try LocalReport(catalog: model, links: [wrong], xunit: Data("<testsuites/>".utf8))
        }
    }
}

@Test
func rejectNoncanonicalAnchorPaths() throws {
    let input = try Fixture()
    let original = "Sources/RouteExample/RouteExample.swift"
    for path in ["/tmp/RouteExample.swift", "../outside/RouteExample.swift", "./\(original)", "Sources//RouteExample.swift"] {
        let passport = String(decoding: input.passport, as: UTF8.self).replacingOccurrences(of: original, with: path)
        #expect(throws: Catalog.Problem.self) { try input.project(passport: Data(passport.utf8)) }
    }
}

@Test
func rejectAmbiguousJSONBeforeProjecting() throws {
    let input = try Fixture()
    let passport = String(decoding: input.passport, as: UTF8.self).replacingOccurrences(
        of: #""path": "Sources/RouteExample/RouteExample.swift""#,
        with: #""path": "Sources/Other.swift", "p\u0061th": "Sources/RouteExample/RouteExample.swift""#)
    #expect(throws: Catalog.Problem.self) { try input.project(passport: Data(passport.utf8)) }
    let mapping = String(decoding: input.mapping, as: UTF8.self).replacingOccurrences(
        of: #""namespace": "RouteSpec""#, with: #""namespace": "OtherSpec", "namespace": "RouteSpec""#)
    #expect(throws: Catalog.Problem.self) { try input.project(mapping: Data(mapping.utf8)) }
    let catalog = String(decoding: input.catalog, as: UTF8.self).replacingOccurrences(
        of: #""mode" : "pinned""#, with: #""mode": "other", "mode" : "pinned""#)
    #expect(throws: Catalog.Problem.self) { try Catalog.read(Data(catalog.utf8)) }
}

@Test
func interpretOnlyTheSelectedContractLocatorAndBinding() throws {
    let input = try Fixture()
    let passport = try edit(input.passport) { object in
        var spec = try #require(object["spec"] as? Object)
        var references = try #require(spec["contract_refs"] as? [Object])
        references.append(["id": "provider-constraint", "relation": "constrained_by", "provider": "adr",
                           "locator": ["workspace": ["name": "design"]]])
        spec["contract_refs"] = references
        var intent = try #require(spec["intent"] as? Object)
        var criteria = try #require(intent["acceptance_criteria"] as? [Object])
        criteria.append(["id": "local-only", "text": "An independent local criterion"])
        intent["acceptance_criteria"] = criteria
        spec["intent"] = intent
        var implementation = try #require(spec["implementation"] as? Object)
        var bindings = try #require(implementation["bindings"] as? [Object])
        bindings.append(["id": "local-binding", "acceptance_criteria_ids": ["local-only"],
                         "element_ids": ["candidate-selection"]])
        implementation["bindings"] = bindings
        spec["implementation"] = implementation
        object["spec"] = spec
    }
    let projected = try Catalog.read(input.project(passport: passport))
    #expect(projected.contract?.reference == "route-contract")
    #expect(projected.sites[0].binding == "selection-binding")
    #expect(projected.sites[0].criteria == ["deterministic-selection"])
}

@Test
func validateOriginBeforeUsingScenario() throws {
    let input = try Fixture()
    #expect(throws: Catalog.Problem.self) { try input.withNode({ $0 + "\n" }, repin: false) }
    for change in [("DEMO-ROUTE-001", "DEMO-ROUTE-002"), ("status: reviewed", "status: idea"),
                   ("DEMO-SPEC-0001", "DEMO-SPEC-0002")] {
        #expect(throws: Catalog.Problem.self) {
            try input.withNode { $0.replacingOccurrences(of: change.0, with: change.1) }
        }
    }
    #expect(throws: Catalog.Problem.self) {
        try input.withNode { $0 + "    - id: DEMO-ROUTE-001\n" }
    }
    for change in [("route-demo", "another-demo"), ("specs/nodes/", "../specs/nodes/")] {
        let bad = String(decoding: input.passport, as: UTF8.self)
            .replacingOccurrences(of: change.0, with: change.1)
        #expect(throws: Catalog.Problem.self) { try input.project(passport: Data(bad.utf8)) }
    }
}

@Test
func requireOneMatchingBindingAndProbe() throws {
    let input = try Fixture()
    for (section, key) in [("implementation", "bindings"), ("evidence", "probes")] {
        let ambiguous = try edit(input.passport) { object in
            var spec = try #require(object["spec"] as? Object)
            var parent = try #require(spec[section] as? Object)
            var array = try #require(parent[key] as? [Object])
            var copy = try #require(array.first)
            copy["id"] = "other-entry"
            array.append(copy)
            parent[key] = array
            spec[section] = parent
            object["spec"] = spec
        }
        #expect(throws: Catalog.Problem.self) { try input.project(passport: ambiguous) }
    }
    for key in ["criterion", "element"] {
        let missing = try edit(input.mapping) { $0[key] = "unknown" }
        #expect(throws: Catalog.Problem.self) { try input.project(mapping: missing) }
    }
}

@Test
func onlySelectedScenarioCanRequestPorts() throws {
    let input = try Fixture()
    let unrequested = try input.withNode {
        $0.replacingOccurrences(of: "      requires: [roads.read]\n", with: "") +
            "    - id: OTHER\n      requires: [roads.read]\n"
    }
    let empty = try Catalog.read(unrequested)
    #expect(empty.ports.isEmpty)
    #expect(empty.sites[0].requires.isEmpty)
    #expect(!empty.generatedSource.contains("RoadReading"))
    let noPorts = try edit(input.mapping) { $0["ports"] = [] }
    #expect(throws: Catalog.Problem.self) { try input.project(mapping: noPorts) }
    for invalid in ["missing", "roads.read, roads.read"] {
        #expect(throws: Catalog.Problem.self) {
            try input.withNode { $0.replacingOccurrences(of: "roads.read", with: invalid) }
        }
    }
}

@Test
func rejectCatalogConflicts() throws {
    let input = try Fixture()
    let duplicate = try edit(input.mapping) { object in
        try editFirst(&object, "obligations") { $0["code"] = 17 }
    }
    #expect(throws: Catalog.Problem.self) { try input.project(mapping: duplicate) }
    let stale = try edit(input.catalog) { object in
        try editFirst(&object, "obligations") { $0["criterion"] = "unknown" }
    }
    #expect(throws: Catalog.Problem.self) { try Catalog.read(stale) }
}

private struct NativeFixture {
    let fixture: Fixture
    let node, passport, declaration, mapping: Data

    init() throws {
        let route = try Fixture()
        fixture = route
        let old = try Data(contentsOf: route.workspace.appendingPathComponent("specs/nodes/DEMO-SPEC-0001.yaml"))
        let plain = Data(String(decoding: old, as: UTF8.self)
            .replacingOccurrences(of: "      requires: [roads.read]\n", with: "").utf8)
        node = plain
        let revision = Catalog.sha256(plain)
        passport = Data(String(decoding: route.passport, as: UTF8.self)
            .replacingOccurrences(of: Catalog.sha256(old), with: revision).utf8)
        declaration = Data("""
        {"version":1,"workspace":"route-demo","node":"DEMO-SPEC-0001","revision":"\(revision)",
         "scenario":"DEMO-ROUTE-001","binding":"selection-binding","criterion":"deterministic-selection",
         "element":"candidate-selection","requires":["roads.read"]}
        """.utf8)
        mapping = try Self.pin(route.mapping, to: declaration)
    }

    static func pin(_ mapping: Data, to declaration: Data) throws -> Data {
        try edit(mapping) {
            $0["native"] = ["profile": "bdd_scenarios_v1", "capabilitiesDigest": Catalog.sha256(declaration)]
        }
    }

    func project(mapping: Data? = nil, declaration: Data? = nil,
                 validate: @escaping (URL, Catalog.Contract) throws -> Void = { _, _ in }) throws -> Data {
        let manager = FileManager.default
        let temp = ProcessInfo.processInfo.environment["TMPDIR"].map { URL(fileURLWithPath: $0) }
            ?? manager.temporaryDirectory
        let copy = temp.appendingPathComponent(UUID().uuidString)
        try manager.copyItem(at: fixture.workspace, to: copy)
        defer { try? manager.removeItem(at: copy) }
        try node.write(to: copy.appendingPathComponent("specs/nodes/DEMO-SPEC-0001.yaml"))
        return try CatalogProjection.project(workspace: copy, passport: passport, mapping: mapping ?? self.mapping,
            native: .init(declaration: declaration ?? self.declaration, validate: validate))
    }
}

@Test
func nativeCapabilityBindsToExactScenarioAndReader() throws {
    let fixture = try NativeFixture()
    let bytes = try fixture.project { url, contract in
        let raw = try Data(contentsOf: url)
        #expect(raw == fixture.node)
        #expect(Catalog.sha256(raw) == contract.revision)
        #expect(contract.scenario == "DEMO-ROUTE-001")
    }
    let model = try Catalog.read(bytes)
    #expect(model.mode == "specgraph_native")
    #expect(model.native?.capabilitiesDigest == Catalog.sha256(fixture.declaration))
    #expect(model.sites[0].requires == ["roads.read"])
    #expect(model.generatedSource.contains("any `RoadReading`"))
    try CatalogProjection.verify(bytes, against: fixture.project())
    #expect(throws: Catalog.Problem.self) {
        try fixture.project { _, _ in throw Catalog.Problem("reader rejected native scenario") }
    }
    #expect(throws: Catalog.Problem.self) { try fixture.fixture.project(mapping: fixture.mapping) }
    #expect(throws: Catalog.Problem.self) { try fixture.project(mapping: fixture.fixture.mapping) }
    #expect(throws: Catalog.Problem.self) { try fixture.project(declaration: fixture.declaration + Data([10])) }
    #expect(throws: Catalog.Problem.self) {
        try CatalogProjection.project(workspace: fixture.fixture.workspace, passport: fixture.fixture.passport,
            mapping: fixture.mapping, native: .init(declaration: fixture.declaration) { _, _ in })
    }
    let conflict = try edit(fixture.mapping) { $0["requires"] = ["roads.read"] }
    #expect(throws: Catalog.Problem.self) { try fixture.project(mapping: conflict) }
}

@Test
func rejectRepinnedCapabilityForAnotherOperationOrPort() throws {
    let fixture = try NativeFixture()
    for key in ["criterion", "binding", "workspace", "node", "revision", "scenario", "element", "unknown"] {
        let changed = try edit(fixture.declaration) { $0[key] = "other" }
        let mapping = try NativeFixture.pin(fixture.mapping, to: changed)
        #expect(throws: Catalog.Problem.self) { try fixture.project(mapping: mapping, declaration: changed) }
    }
    for ports in [[], ["roads.write"], ["roads.read", "roads.read"]] {
        let changed = try edit(fixture.declaration) { $0["requires"] = ports }
        let mapping = try NativeFixture.pin(fixture.mapping, to: changed)
        #expect(throws: Catalog.Problem.self) { try fixture.project(mapping: mapping, declaration: changed) }
    }
    let duplicate = Data(String(decoding: fixture.declaration, as: UTF8.self)
        .replacingOccurrences(of: "\"version\":1", with: "\"version\":1,\"version\":1").utf8)
    let mapping = try NativeFixture.pin(fixture.mapping, to: duplicate)
    #expect(throws: Catalog.Problem.self) { try fixture.project(mapping: mapping, declaration: duplicate) }
}
