import Foundation
import SpecLink
import SpecTesting
import SpecificationCore
import CatalogModel
import Testing

private enum Keys {
    static let entry = SpecSite(code: 7, catalogDigest: "test")
    static let other = SpecSite(code: 9, catalogDigest: "test")
    static let caseA = TestObligation(code: 11, catalogDigest: "test")
    static let consumerRole = SpecRole<DecisionPoint.Argument>(
        elementID: "receive", probeID: "input", field: "received", catalogDigest: "test")
    static let outputRole = SpecRole<DecisionPoint.Result>(
        elementID: "finish", probeID: "output", field: "returned", catalogDigest: "test")
}

private final class Capture: ProbeSink, @unchecked Sendable {
    private let lock = NSLock()
    private var buffer: [ProbeHit] = []
    func offer(_ hit: ProbeHit) { lock.withLock { buffer.append(hit) } }
    var hits: [ProbeHit] { lock.withLock { buffer } }
}

@SpecScope(Keys.entry)
private func increment(_ value: Int) -> Int { value + 1 }

@Implements(Keys.other)
private func linkedOnly() -> Int { 5 }

private struct Payload {
    let value: Int
    var projected: Int { preconditionFailure("A direct call must not evaluate the recording projection") }
}

@Consumes(Keys.consumerRole, input: \Payload.projected)
private func receive(_ payload: Payload) -> Int { payload.value }

@Produces(Keys.outputRole)
private func finish(_ value: Int) -> Int { value * 2 }

@Test
func roleDeclarationsPreserveDirectCallsWithoutProbing() {
    let sink = Capture()
    let result = SpecRuntime.withOperation(15, sink: sink) {
        finish(receive(Payload(value: 21)))
    }
    #expect(result == 42)
    #expect(sink.hits.isEmpty)
}

private enum Rejection: Error { case expected }

@SpecScope(Keys.entry)
private func rejected() throws(Rejection) -> Int { throw .expected }

@SpecScope(Keys.entry)
private func cancelled() async throws -> Int {
    await Task.yield()
    throw CancellationError()
}

@Test
func disabledPathAndImplicitReturn() {
    #expect(increment(41) == 42)
}

@Test
func nestedScopesDoNotLeak() {
    let sink = Capture()
    SpecRuntime.withOperation(10, sink: sink) {
        _ = increment(0)
        _ = linkedOnly()
        SpecRuntime.withOperation(11, sink: sink) { _ = increment(1) }
        _ = increment(2)
    }
    _ = increment(3)
    #expect(sink.hits.map(\.operation) == [10, 11, 10])
    #expect(sink.hits.allSatisfy { $0.site == Keys.entry })
    let declaration = sink.hits.first?.source
    #expect(declaration?.path.hasSuffix("Tests/SpecLinkTests/SpecLinkTests.swift") == true)
    #expect(declaration?.symbol == "increment")
    #expect((declaration?.line ?? 0) > 0 && (declaration?.column ?? 0) > 0)
    #expect(sink.hits.allSatisfy { $0.source == declaration })
}

@Test
func throwStillMeansOnlyEntry() {
    let sink = Capture()
    _ = SpecRuntime.withOperation(12, sink: sink) {
        #expect(throws: Rejection.expected) { try rejected() }
    }
    #expect(sink.hits.count == 1)
}

@Test
func cancellationPropagates() async {
    let sink = Capture()
    _ = await SpecRuntime.withOperation(13, sink: sink) {
        await #expect(throws: CancellationError.self) { try await cancelled() }
    }
    #expect(sink.hits.count == 1)
}

@Test
func contextFollowsChildTasksOnly() async {
    let sink = Capture()
    await SpecRuntime.withOperation(14, sink: sink) {
        _ = await Task { increment(1) }.value
        _ = await Task.detached { increment(2) }.value
    }
    #expect(sink.hits.map(\.operation) == [14])
}

@Test(.verifies(Keys.caseA))
func traitSurvivesDiscovery() {
    let keys = Test.current?.traits.compactMap { ($0 as? Verifies)?.obligation }
    #expect(keys == [Keys.caseA])
}

#if CoreTracing
@Test
func ruleResultIsIndependentFromReachability() {
    let timeline = SpecificationTraceTimeline()
    let recorder = SpecificationTraceRecorder(timeline: timeline)
    let rule = PredicateSpec<Int>(description: "positive") { $0 > 0 }
    let start = timeline.mark()
    let value = SpecificationTraceRuntime.evaluate(rule, -1, recordingTo: recorder)
    let end = timeline.mark()
    #expect(!value)
    #expect(recorder.events.contains { $0.outcome == .unsatisfied })
    #expect(recorder.events.allSatisfy {
        ($0.startPosition?.sequence ?? 0) > start.sequence &&
        ($0.completionPosition?.sequence ?? .max) < end.sequence
    })
}
#endif
