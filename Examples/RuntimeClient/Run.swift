import SpecLinkRuntime

@main
enum Run {
    static func calculate(_ recording: DecisionRecording<UInt32, UInt32, UInt32>?) -> UInt32 {
        DecisionFlow.observe(recording, decide: { 20 }, bind: { $0 + 1 }, consume: { $0 * 2 })
    }

    static func main() async throws {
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
        try checkTurnstile()
        print("off=\(plain) on=\(observed) linked=\(events.count)")
    }

    private static func checkTurnstile() throws {
        var normal = Turnstile(operation: 1)
        var stuck = Turnstile(operation: 2, jammed: true)
        let opened = OutcomeCheck(scope: normal.operation, target: Turnstile.Latch.open)
        let blocked = OutcomeCheck(scope: stuck.operation, target: Turnstile.Latch.open)
        normal.requestPassage()
        stuck.requestPassage()

        let first = stuck.observe(.first)
        stuck.clearJam()
        let later = stuck.observe(.later)
        let success = try opened.check([normal.observe(.first)])
        let failure = try blocked.check([first, later])
        let missing = try blocked.check([later])
        precondition(success == .met && failure == .violated(.locked) && missing == .unknown)
        do {
            _ = try opened.check([later])
            preconditionFailure("Another operation cannot supply the opening")
        } catch OutcomeError.scopeMismatch {}
    }
}

// A local model. The latch sensor reads state independently of command acceptance.
private struct Turnstile {
    enum Command { case unlock, hold }
    enum Latch { case locked, open }
    typealias Reading = EffectObservation<Int, Latch>
    let operation: Int
    var jammed = false
    var latch = Latch.locked

    mutating func requestPassage() {
        _ = DecisionFlow.run(
            decide: { true }, bind: { $0 ? Command.unlock : .hold },
            consume: { command in
                if command == .unlock && !jammed { latch = .open }
                return true
            },
            onDecision: { precondition($0) },
            onInput: { command, _ in precondition(command == .unlock) },
            onReturn: { accepted, _ in precondition(accepted) })
    }

    mutating func clearJam() {
        jammed = false
        latch = .open
    }

    func observe(_ slot: Reading.Slot) -> Reading {
        Reading(scope: operation, slot: slot, value: latch)
    }
}
