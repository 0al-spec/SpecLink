import LaneKit
import SpecLinkRuntime

#if BOUND_LANE
private struct Passes: PassReading {
    func isValid(_ pass: Int) -> Bool { pass == 7 }
}
#endif

@main
enum Visit {
    static func main() async {
        let buffer = AsyncStream<DecisionSample>.makeStream(bufferingPolicy: .bufferingOldest(3))
        let recording = DecisionRecording<String, String, String>(
            decision: { $0 == "priority" ? 1 : 0 },
            input: { $0 == "priority" ? 1 : 0 },
            output: { $0 == "priority" ? 1 : 0 },
            offer: {
                if case .enqueued = buffer.continuation.yield($0) { return true }
                return false
            },
            dropped: { _ in preconditionFailure("Unexpected drop") })
        let pass = 7
        #if BOUND_LANE
        let choose = ChooseLane(.init(pass: Passes()))
        let shown = DecisionFlow.observe(recording, decide: { choose(pass) },
                                         bind: bindLane, consume: showLane)
        #else
        let shown = DecisionFlow.observe(recording, decide: { laneFor(valid: pass == 7) },
                                         bind: { $0 }, consume: { $0 })
        #endif
        buffer.continuation.finish()
        var events = [DecisionSample]()
        for await event in buffer.stream { events.append(event) }
        precondition(shown == "priority" && events.map(\.code) == [1, 1, 1])
        precondition(events[1].point.follows(events[0].point) && events[2].point.follows(events[1].point))
        print("lane=\(shown) linked=\(events.count)")
    }
}
