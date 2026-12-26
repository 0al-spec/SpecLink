import Foundation
import RouteContracts
import SpecLink
import Synchronization

// A fresh, synchronous test fixture. Only the witness reads the write counts.
private final class Road: Sendable {
    private let state = Mutex(RoadState.open)
    private let transitions = Mutex(0)

    var value: RoadState { state.withLock { $0 } }
    var changes: Int { transitions.withLock { $0 } }

    func set(_ next: RoadState) {
        state.withLock { old in
            precondition(old != next, "The control must actually change the road")
            old = next
            transitions.withLock { $0 += 1 }
        }
    }
}

private let sharedRoad = Road()

private func closeGlobalRoad() {
    sharedRoad.set(.closed)
}

private struct Adapter: RoadReading {
    let road: Road
    let afterCapture: @Sendable () -> Void

    var snapshot: RoadSnapshot {
        let captured = RoadSnapshot([.coast: road.value])
        afterCapture()
        return captured
    }
}

private func selector(_ dependencies: RouteSpec.SelectionDependencies) -> CheckedRouteSelector {
    return CheckedRouteSelector(dependencies)
}

private final class Invocation: ProbeSink {
    let operation = UInt64.random(in: 1...UInt64.max)
    let entries = Mutex(0)

    func offer(_ hit: ProbeHit) {
        precondition(hit.site == RouteSpec.selection && hit.operation == operation)
        entries.withLock { $0 += 1 }
    }
}

private struct Witness: Encodable {
    let operationID: String
    let entries: Int
    let captures, protectedChanges, otherChanges, globalChanges: Int
}

private struct Trial {
    let road = Road()
    let other = Road()

    func run(_ effect: @escaping @Sendable () -> Void) -> (Finding, Witness) {
        run(CoastEndpoints(read: { road.value }), effect)
    }

    func run(_ observer: any CoastObservation, _ effect: @escaping @Sendable () -> Void) -> (Finding, Witness) {
        let captures = Mutex(0)
        let initial = sharedRoad.changes
        let adapter = Adapter(road: road) {
            captures.withLock { $0 += 1 }
            effect()
        }
        let select = selector(.init(roads: adapter))
        let request = RouteRequest([RouteCandidate(.coast, isPassable: true)])
        let call = Invocation()
        let id = String(call.operation)
        let (agrees, comparison) = SpecRuntime.withOperation(call.operation, sink: call) {
            observer.around { select(request) }
        }
        let finding = Finding(operationID: id, routeAgrees: agrees, comparison: comparison)
        let witness = Witness(operationID: id, entries: call.entries.withLock { $0 },
                              captures: captures.withLock { $0 }, protectedChanges: road.changes,
                              otherChanges: other.changes, globalChanges: sharedRoad.changes - initial)
        return (finding, witness)
    }
}

@main
enum EffectsPilot {
    static func main() throws {
        let visible = Trial()
        let hidden = Trial()
        let restored = Trial()
        let unavailable = Trial()
        let calls = [
            "unchanged": Trial().run({}),
            "global": Trial().run { closeGlobalRoad() },
            "adapter": visible.run { visible.road.set(.closed) },
            "hidden": hidden.run { hidden.other.set(.closed) },
            "restored": restored.run {
                restored.road.set(.closed)
                restored.road.set(.open)
            },
            "unavailable": unavailable.run(WithoutEndpoints()) { unavailable.road.set(.closed) }
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(calls.mapValues { $0.0 }).write(to: URL(fileURLWithPath: "observations.json"))
        try encoder.encode(calls.mapValues { $0.1 }).write(to: URL(fileURLWithPath: "witness.json"))
    }
}
