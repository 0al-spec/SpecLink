import SpecLinkRuntime

@main
enum Run {
    static func calculate(_ recording: DecisionRecording<UInt32, UInt32, UInt32>?) -> UInt32 {
        DecisionFlow.observe(recording, decide: { 20 }, bind: { $0 + 1 }, consume: { $0 * 2 })
    }

    static func main() async {
        let buffer = AsyncStream<DecisionSample>.makeStream(bufferingPolicy: .bufferingOldest(3))
        let recording = DecisionRecording<UInt32, UInt32, UInt32>(
            decision: { $0 }, input: { $0 }, output: { $0 },
            offer: {
                if case .enqueued = buffer.continuation.yield($0) { return true }
                return false
            }, dropped: { _ in preconditionFailure("Unexpected drop") })
        let plain = calculate(nil)
        let observed = calculate(recording)
        buffer.continuation.finish()
        var events = [DecisionSample]()
        for await event in buffer.stream { events.append(event) }
        precondition(plain == 42 && observed == plain)
        precondition(events.map(\.code) == [20, 21, 42])
        precondition(events[1].point.follows(events[0].point))
        precondition(events[2].point.follows(events[1].point))
        print("off=\(plain) on=\(observed) linked=\(events.count)")
    }
}
