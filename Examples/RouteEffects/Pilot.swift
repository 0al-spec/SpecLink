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

private func select(_ dependencies: RouteSpec.SelectionDependencies, _ request: RouteRequest,
                    directWrite: Bool) -> Result<RouteChoice, RouteViolation> {
    if directWrite { closeGlobalRoad() }
    return CheckedRouteSelector(dependencies)(request)
}

private final class Invocation: ProbeSink {
    let operation = UInt64.random(in: 1...UInt64.max)
    let entries = Mutex(0)
    let globalAtEntry = Mutex(0)

    func offer(_ hit: ProbeHit) {
        precondition(hit.site == RouteSpec.selection && hit.operation == operation)
        // The entry probe runs before the selector asks the adapter for its snapshot.
        globalAtEntry.withLock { $0 = sharedRoad.changes }
        entries.withLock { $0 += 1 }
    }
}

private struct Witness: Encodable {
    let operationID: String
    let entries: Int
    let captures, protectedChanges, otherChanges, globalChangesAtEntry, globalChanges: Int
}

private struct Trial {
    let road = Road()
    let other = Road()

    func run(directWrite: Bool = false, afterCapture: @escaping @Sendable () -> Void = {}) -> (Finding, Witness) {
        run(CoastEndpoints(read: { road.value }), directWrite: directWrite, afterCapture: afterCapture)
    }

    func run(_ observer: any CoastObservation, directWrite: Bool = false,
             afterCapture: @escaping @Sendable () -> Void = {}) -> (Finding, Witness) {
        let captures = Mutex(0)
        let initial = sharedRoad.changes
        let adapter = Adapter(road: road) {
            captures.withLock { $0 += 1 }
            afterCapture()
        }
        let dependencies = RouteSpec.SelectionDependencies(roads: adapter)
        let request = RouteRequest([RouteCandidate(.coast, isPassable: true)])
        let call = Invocation()
        let id = String(call.operation)
        let (agrees, comparison) = SpecRuntime.withOperation(call.operation, sink: call) {
            observer.around {
                precondition(sharedRoad.changes == initial, "Global write preceded the observed call")
                return select(dependencies, request, directWrite: directWrite)
            }
        }
        let finding = Finding(operationID: id, routeAgrees: agrees, comparison: comparison)
        let witness = Witness(operationID: id, entries: call.entries.withLock { $0 },
                              captures: captures.withLock { $0 }, protectedChanges: road.changes,
                              otherChanges: other.changes,
                              globalChangesAtEntry: call.globalAtEntry.withLock { $0 } - initial,
                              globalChanges: sharedRoad.changes - initial)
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
            "unchanged": Trial().run(),
            "global": Trial().run(directWrite: true),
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
