import Foundation

/// Identity is created by the call boundary. Equal values never imply a link.
public struct DecisionReference<Stage>: Equatable, Hashable, Sendable {
    public let operationID: UUID
    public let callID: UUID
    public let eventID: UUID

    fileprivate init(operationID: UUID, callID: UUID) {
        self.operationID = operationID
        self.callID = callID
        eventID = UUID()
    }
}

/// Metadata that can also be retained when the recording queue is full.
/// Only the runtime can construct a point. The type of the previous reference
/// distinguishes receiving an argument from observing its return.
public struct DecisionPoint: Equatable, Sendable {
    public enum Choice: Sendable {}
    public enum Argument: Sendable {}
    public enum Result: Sendable {}

    public enum Link: Equatable, Sendable {
        case decision(DecisionReference<Choice>)
        case input(DecisionReference<Argument>, after: DecisionReference<Choice>)
        case output(DecisionReference<Result>, after: DecisionReference<Argument>)
    }

    public let link: Link

    fileprivate init(_ link: Link) { self.link = link }

    public func follows(_ earlier: Self) -> Bool {
        switch (link, earlier.link) {
        case let (.input(_, after: reference), .decision(parent)): reference == parent
        case let (.output(_, after: reference), .input(parent, after: _)): reference == parent
        default: false
        }
    }
}

/// A client projects values to its own small vocabulary. The recorder never
/// receives an application's raw arguments, outputs or thrown errors.
public struct DecisionSample: Equatable, Sendable {
    public let point: DecisionPoint
    public let code: UInt32
}

/// Create one recording per application operation. Reusing it for several
/// calls is safe. Each call allocates a fresh chain, including after suspension.
public struct DecisionRecording<Decision, Input, Output>: Sendable {
    public let operationID: UUID
    fileprivate let decision: @Sendable (Decision) -> UInt32
    fileprivate let input: @Sendable (Input) -> UInt32
    fileprivate let output: @Sendable (Output) -> UInt32
    private let offer: @Sendable (DecisionSample) -> Bool
    private let dropped: @Sendable (DecisionPoint) -> Void

    /// Keep projections pure and callbacks bounded. Offer to a local buffer
    /// without waiting for I/O. Return false to report a drop out of band.
    public init(operationID: UUID = UUID(),
                decision: @escaping @Sendable (Decision) -> UInt32,
                input: @escaping @Sendable (Input) -> UInt32,
                output: @escaping @Sendable (Output) -> UInt32,
                offer: @escaping @Sendable (DecisionSample) -> Bool,
                dropped: @escaping @Sendable (DecisionPoint) -> Void) {
        self.operationID = operationID
        self.decision = decision
        self.input = input
        self.output = output
        self.offer = offer
        self.dropped = dropped
    }

    fileprivate func record(_ link: DecisionPoint.Link, _ code: UInt32) {
        let point = DecisionPoint(link)
        if !offer(.init(point: point, code: code)) { dropped(point) }
    }
}

/// References are created only as the call reaches each boundary. If an
/// offer fails, later samples retain the original ID so a gap stays visible.
private struct DecisionCall<Decision, Input, Output> {
    let recording: DecisionRecording<Decision, Input, Output>
    let callID = UUID()

    func choose(_ value: Decision) -> DecisionReference<DecisionPoint.Choice> {
        let here = DecisionReference<DecisionPoint.Choice>(operationID: recording.operationID, callID: callID)
        recording.record(.decision(here), recording.decision(value))
        return here
    }

    func receive(_ value: Input, after parent: DecisionReference<DecisionPoint.Choice>)
        -> DecisionReference<DecisionPoint.Argument> {
        let here = DecisionReference<DecisionPoint.Argument>(operationID: recording.operationID, callID: callID)
        recording.record(.input(here, after: parent), recording.input(value))
        return here
    }

    func returned(_ value: Output, after parent: DecisionReference<DecisionPoint.Argument>) {
        let here = DecisionReference<DecisionPoint.Result>(operationID: recording.operationID, callID: callID)
        recording.record(.output(here, after: parent), recording.output(value))
    }
}

extension DecisionFlow {
    /// Pass nil to skip both projection and recording.
    public static func observe<Decision, Input, Output>(
        _ recording: DecisionRecording<Decision, Input, Output>?,
        decide: () throws -> Decision, bind: (Decision) throws -> Input, consume: (Input) throws -> Output
    ) rethrows -> Output {
        guard let recording else { return try consume(bind(decide())) }
        let call = DecisionCall(recording: recording)
        return try linked(decide: decide, bind: bind, consume: consume,
                          onDecision: call.choose, onInput: call.receive, onReturn: call.returned)
    }

    /// A synchronous client can observe projected values on the caller's
    /// isolation domain without retaining the input or requiring it to be Sendable.
    static func recording<Decision, Input>(
        operationID: UUID,
        decide: () throws -> Decision, bind: (Decision) throws -> Input, consume: (Input) throws -> Bool,
        decision: (Decision) -> UInt32, input: (Input) -> UInt32,
        caller: (DecisionReference<DecisionPoint.Choice>) -> Void,
        offering: (Input, DecisionReference<DecisionPoint.Argument>) -> Void,
        sample: (DecisionSample) -> Void
    ) rethrows -> Bool {
        let callID = UUID()
        return try linked(decide: decide, bind: bind, consume: consume, onDecision: { value in
            let choice = DecisionReference<DecisionPoint.Choice>(operationID: operationID, callID: callID)
            caller(choice)
            sample(.init(point: DecisionPoint(.decision(choice)), code: decision(value)))
            return choice
        }, onInput: { actual, choice in
            let argument = DecisionReference<DecisionPoint.Argument>(operationID: operationID, callID: callID)
            sample(.init(point: DecisionPoint(.input(argument, after: choice)), code: input(actual)))
            offering(actual, argument)
            return argument
        }, onReturn: { accepted, argument in
            let result = DecisionReference<DecisionPoint.Result>(operationID: operationID, callID: callID)
            sample(.init(point: DecisionPoint(.output(result, after: argument)), code: accepted ? 1 : 0))
        })
    }

    /// Stay on the caller's isolation domain. No detached tasks, cancellation
    /// checks, retries or synthetic successes are introduced by observation.
    public nonisolated(nonsending) static func observeAsync<Decision, Input, Output>(
        _ recording: DecisionRecording<Decision, Input, Output>?,
        decide: nonisolated(nonsending) () async throws -> Decision,
        bind: nonisolated(nonsending) (Decision) async throws -> Input,
        consume: nonisolated(nonsending) (Input) async throws -> Output
    ) async rethrows -> Output {
        let call = recording.map { DecisionCall(recording: $0) }
        let decision = try await decide()
        let choice = call?.choose(decision)
        let input = try await bind(decision)
        let argument = choice.flatMap { call?.receive(input, after: $0) }
        let output = try await consume(input)
        if let argument { call?.returned(output, after: argument) }
        return output
    }
}
