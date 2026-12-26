import Foundation
import RouteContracts
import SpecLink
import SpecificationCore
import Testing

// Observe entry, snapshot reads and body invocations independently, without recording payloads.
final class Witness: ProbeSink, RoadReading, @unchecked Sendable {
    @TaskLocal static var active: Witness?
    private let lock = NSLock()
    private var roads: RoadSnapshot
    private var reads = 0
    private var calls = 0
    private var entries: [ProbeHit] = []

    init(_ states: [Route: RoadState]) { roads = RoadSnapshot(states) }

    var snapshot: RoadSnapshot {
        lock.withLock {
            reads += 1
            let captured = roads
            roads = RoadSnapshot([.coast: .closed, .valley: .open])
            return captured
        }
    }

    func offer(_ hit: ProbeHit) { lock.withLock { entries.append(hit) } }
    func enteredBody() { lock.withLock { calls += 1 } }

    func invoke(
        expectingCalls: Int? = nil,
        _ body: () -> Result<RouteChoice, RouteViolation>
    ) -> Result<RouteChoice, RouteViolation> {
        let result = Self.$active.withValue(self) {
            SpecRuntime.withOperation(42, sink: self, perform: body)
        }
        let (hits, snapshots, executions) = lock.withLock { (entries, reads, calls) }
        #expect(hits.count == 1)
        #expect(hits.first?.site == RouteSpec.selection)
        #expect(hits.first?.operation == 42)
        #expect(snapshots == 1)
        // Only the deliberately instrumented fixtures expose a body counter.
        if let expectingCalls { #expect(executions == expectingCalls) }
        return result
    }
}

// Deliberately ignore the request. A contract must reject these proposals at the boundary.
@SpecObject(RouteSpec.selection, contract: RouteRules.self)
struct AlwaysCoast {
    func callAsFunction(_ request: RouteRequest) -> Result<RouteChoice, RouteViolation> {
        Witness.active?.enteredBody()
        return .selected(.coast)
    }
}

@SpecObject(RouteSpec.selection, contract: RouteRules.self)
struct AlwaysValley {
    func callAsFunction(_ request: RouteRequest) -> Result<RouteChoice, RouteViolation> {
        Witness.active?.enteredBody()
        return .selected(.valley)
    }
}

@SpecObject(RouteSpec.selection, contract: RouteRules.self)
struct AlwaysNoPath {
    func callAsFunction(_ request: RouteRequest) -> Result<RouteChoice, RouteViolation> {
        Witness.active?.enteredBody()
        return .noPath
    }
}
