/// Observe one synchronous call at its actual boundaries. Projections and event
/// references belong to the caller. Nothing is stored in a task or global sink.
public enum DecisionFlow {
    /// The binding can change the type or value. The input observer sees exactly
    /// the argument passed to consume. The final observer sees its return value.
    /// A throwing stage propagates its error without inventing later events.
    public static func run<Decision, Input, Output, Reference>(
        decide: () throws -> Decision,
        bind: (Decision) throws -> Input,
        consume: (Input) throws -> Output,
        onDecision: (Decision) -> Reference,
        onInput: (Input, Reference) -> Reference,
        onReturn: (Output, Reference) -> Void
    ) rethrows -> Output {
        try linked(decide: decide, bind: bind, consume: consume,
                   onDecision: onDecision, onInput: onInput, onReturn: onReturn)
    }

    // The runtime uses distinct stage types while run accepts a common reference.
    static func linked<Decision, Input, Output, Choice, Argument>(
        decide: () throws -> Decision,
        bind: (Decision) throws -> Input,
        consume: (Input) throws -> Output,
        onDecision: (Decision) -> Choice,
        onInput: (Input, Choice) -> Argument,
        onReturn: (Output, Argument) -> Void
    ) rethrows -> Output {
        let decision = try decide()
        let decisionEvent = onDecision(decision)
        let input = try bind(decision)
        let inputEvent = onInput(input, decisionEvent)
        let output = try consume(input)
        onReturn(output, inputEvent)
        return output
    }
}
