import SpecLinkRuntime

public struct Journal: Sendable {
    let offer: @Sendable (DecisionSample) -> Bool
    let dropped: @Sendable (DecisionPoint) -> Void

    public init(offer: @escaping @Sendable (DecisionSample) -> Bool,
                dropped: @escaping @Sendable (DecisionPoint) -> Void) {
        self.offer = offer
        self.dropped = dropped
    }
}

public struct Use: Sendable {
    let owner: TraceOperation
    let site: UInt64
    let journal: Journal
}

/// Projected fields for the native recorder. The selected value's projection
/// belongs to the producer and can be checked against this separate witness.
public struct Binding<Value, Input, Output>: Sendable {
    let decision: @Sendable (Value) -> UInt32
    let input: @Sendable (Input) -> UInt32
    let output: @Sendable (Output) -> UInt32

    public init(decision: @escaping @Sendable (Value) -> UInt32,
                input: @escaping @Sendable (Input) -> UInt32,
                output: @escaping @Sendable (Output) -> UInt32) {
        self.decision = decision
        self.input = input
        self.output = output
    }
}

extension Selection where Value: Sendable {
    public func deliver<Input, Output>(
        to use: Use, through binding: Binding<Value, Input, Output>,
        bind: (Value) throws -> Input, consume: (Input) throws -> Output,
        onAbstention: () throws -> Output
    ) rethrows -> Output {
        guard case let .selected(value) = outcome else {
            use.owner.observe(self, at: use.site, sample: nil)
            return try onAbstention()
        }
        let recording = DecisionRecording(
            operationID: use.owner.pins.operation,
            decision: binding.decision, input: binding.input, output: binding.output,
            offer: { sample in
                use.owner.observe(self, at: use.site, sample: sample)
                return use.journal.offer(sample)
            },
            dropped: use.journal.dropped
        )
        return try DecisionFlow.observe(recording, decide: { value }, bind: bind, consume: consume)
    }
}
