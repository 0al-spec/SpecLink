import Foundation
import RouteContracts
import SpecLink
import SpecificationCore
import Testing

private let coast = RouteCandidate(.coast, isPassable: true)
private let valley = RouteCandidate(.valley, isPassable: true)
private let hills = RouteCandidate(.hills, isPassable: false)

@Test
func selectionFollowsRequestOrderAndPreservesRepeatedCandidates() {
    let roads = RoadSnapshot([.coast: .open, .hills: .open, .valley: .open])
    let select = CheckedRouteSelector(.init(roads: roads))
    #expect(select(RouteRequest([hills, coast, valley])) == .success(.selected(.coast)))
    #expect(select(RouteRequest([hills, valley, coast])) == .success(.selected(.valley)))
    let laterHills = RouteCandidate(.hills, isPassable: true)
    #expect(select(RouteRequest([hills, laterHills, coast])) == .success(.selected(.hills)))
    #expect(select(RouteRequest([hills, coast, laterHills])) == .success(.selected(.coast)))
}

@Test
func completeRequestWithoutAnEligibleCandidateReturnsNoPath() {
    let roads = RoadSnapshot([.coast: .closed, .hills: .open, .valley: .closed])
    let select = CheckedRouteSelector(.init(roads: roads))
    let openHills = RouteCandidate(.hills, isPassable: true)
    #expect(select(RouteRequest([coast, openHills])) == .success(.selected(.hills)))
    #expect(select(RouteRequest([hills, coast])) == .success(.noPath))
    #expect(select(RouteRequest([coast, valley])) == .success(.noPath))
    #expect(select(RouteRequest([])) == .success(.noPath))
}

// Observe entry, snapshot reads and body invocations independently, without recording payloads.
private final class Witness: ProbeSink, RoadReading, @unchecked Sendable {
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
private struct AlwaysCoast {
    func callAsFunction(_ request: RouteRequest) -> Result<RouteChoice, RouteViolation> {
        Witness.active?.enteredBody()
        return .selected(.coast)
    }
}

@SpecObject(RouteSpec.selection, contract: RouteRules.self)
private struct AlwaysValley {
    func callAsFunction(_ request: RouteRequest) -> Result<RouteChoice, RouteViolation> {
        Witness.active?.enteredBody()
        return .selected(.valley)
    }
}

@SpecObject(RouteSpec.selection, contract: RouteRules.self)
private struct AlwaysNoPath {
    func callAsFunction(_ request: RouteRequest) -> Result<RouteChoice, RouteViolation> {
        Witness.active?.enteredBody()
        return .noPath
    }
}

@Test
func unknownRoadAfterAnOpenCandidateRecordsEntryAndSkipsBody() {
    let witness = Witness([.coast: .open])
    let select = AlwaysCoast(.init(roads: witness))
    let result = witness.invoke(expectingCalls: 0) { select(RouteRequest([coast, hills])) }
    #expect(result == .failure(.preconditionFailed(.knownRoads)))
}

@Test
func unknownRoadAlsoRejectsAnImpassableCandidate() {
    let roads = RoadSnapshot([.coast: .open, .hills: .unknown])
    let select = CheckedRouteSelector(.init(roads: roads))
    #expect(select(RouteRequest([coast, hills])) == .failure(.preconditionFailed(.knownRoads)))
}

@Test
func liveClosureAfterCaptureDoesNotInvalidateTheOriginalChoice() {
    let roads: [Route: RoadState] = [.coast: .open, .valley: .open]
    let request = RouteRequest([coast, valley])
    let live = Witness(roads)
    let checked = CheckedRouteSelector(.init(roads: live))
    let choice = live.invoke { checked(request) }
    #expect(choice == .success(.selected(.coast)))

    let witness = Witness(roads)
    let select = AlwaysCoast(.init(roads: witness))
    let result = witness.invoke(expectingCalls: 1) { select(request) }
    #expect(result == .success(.selected(.coast)))
}

@Test
func postconditionWithholdsClosedAndImpassableChoices() {
    func check(_ road: RoadState, _ candidates: [RouteCandidate]) {
        let witness = Witness([.coast: road, .valley: .open])
        let select = AlwaysCoast(.init(roads: witness))
        let result = witness.invoke(expectingCalls: 1) { select(RouteRequest(candidates)) }
        #expect(result == .failure(.postconditionFailed(.firstAvailable)))
    }
    check(.closed, [coast, valley])
    check(.open, [RouteCandidate(.coast, isPassable: false), valley])
}

@Test
func postconditionWithholdsLaterChoiceAndFalseAbsenceForTheSameRequest() {
    let roads: [Route: RoadState] = [.coast: .open, .valley: .open]
    let request = RouteRequest([coast, valley])
    let later = Witness(roads)
    let selectValley = AlwaysValley(.init(roads: later))
    let choice = later.invoke(expectingCalls: 1) { selectValley(request) }
    #expect(choice == .failure(.postconditionFailed(.firstAvailable)))

    let absent = Witness(roads)
    let selectNothing = AlwaysNoPath(.init(roads: absent))
    let noPath = absent.invoke(expectingCalls: 1) { selectNothing(request) }
    #expect(noPath == .failure(.postconditionFailed(.firstAvailable)))
}
