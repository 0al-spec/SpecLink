import CatalogModel
import Foundation
import SpecEvidence
import Testing

/// A caller can install a new comparison for an existing, local declaration.
/// This projection compares three values only. It cannot stand in for the
/// built-in verifier of the released Supervisor document.
private struct Projection {
    var fixture: PromptFixture
    var request: Data
    let profile = LocalUseProfile(name: "folded_task_v1",
        decision: .init(element: "select", name: "selected_id"),
        consumer: .init(element: "render", name: "bound_id", equal: { $0.lowercased() == $1.lowercased() }),
        output: .init(element: "publish", name: "disposition", display: ["emitted", "stale_preview"]),
        outputLink: "render_event_id")

    init() throws {
        var f = try PromptFixture.synthetic()
        f.plan = try changing(f.plan, "profile", to: "folded_task_v1")
        try f.change(1, "bound_id", "sg-spec-9001")
        fixture = f
        request = try JSONSerialization.data(withJSONObject: [
            "operationID": "example", "artifactDigest": Catalog.sha256(f.environment),
            "revision": "a7531de82c0fd30160fd0c08c6c3cb76497c21b1",
            "binding": "prompt-binding", "criterion": "prompt-agrees", "usePlanDigest": Catalog.sha256(f.plan),
            "delivery": ["environment": "local", "platform": "supervisor-dry-run"],
            "expected": ["decision": "SG-SPEC-9001", "consumer": "SG-SPEC-9001", "output": "emitted"]
        ])
    }

    func report(_ events: () throws -> [Data]) throws -> UseReport {
        try UseVerifier.local(profile: profile, passport: fixture.passport, usePlan: fixture.plan,
                              request: request, observations: events)
    }

    mutating func repin() throws {
        fixture.plan = try changing(fixture.plan, "passport_digest", to: Catalog.sha256(fixture.passport))
        request = try changing(request, "usePlanDigest", to: Catalog.sha256(fixture.plan))
    }
}

@Test
func trustedLocalCodeOwnsTheComparison() throws {
    var p = try Projection()
    let positive = try p.report { p.fixture.events }
    #expect(positive.status == .consistent)
    #expect(positive.context.profile == "folded_task_v1")
    #expect(positive.context.contract == nil)
    try p.fixture.change(1, "bound_id", "private argument")
    let mismatch = try p.report { p.fixture.events.reversed() }
    #expect(mismatch.status == .inconsistent)
    #expect(mismatch.findings.first?.field == "bound_id")
    #expect(mismatch.findings.first?.observed == nil)
    #expect(mismatch.matches.map(\.value) == ["emitted"])
    p.fixture.events.remove(at: 1)
    let gap = try p.report { p.fixture.events }
    #expect(gap.status == .missingEvidence && gap.matches.isEmpty)
}

@Test
func malformedProfileCannotOpenTheJournal() throws {
    func unexpected() -> [Data] {
        Issue.record("Unexpected journal access")
        return []
    }
    var p = try Projection()
    p.fixture.plan = try changing(p.fixture.plan, "profile", to: "uninstalled_v1")
    #expect(throws: Catalog.Problem.self) { try p.report(unexpected) }
    try p.repin()
    #expect(try p.report(unexpected).status == .unsupported)
    p.fixture.plan = try changing(p.fixture.plan, "consumer.element_id", to: "select")
    try p.repin()
    #expect(throws: Catalog.Problem.self) { try p.report(unexpected) }
    for (old, new) in [("bound_id", "other_field"), ("render_event_id", "wrong_link"),
                       ("consumes", "evaluates"), ("operation_id", "invocation_id")] {
        var changed = try Projection()
        let original = String(decoding: changed.fixture.passport, as: UTF8.self)
        let bytes = original.replacingOccurrences(of: old, with: new)
        #expect(bytes != original)
        changed.fixture.passport = Data(bytes.utf8)
        try changed.repin()
        #expect(throws: (any Error).self) { try changed.report(unexpected) }
    }
}
