import Foundation

private struct DeliverySink: Sendable {
    let offer: @Sendable (DeliveryEvent) -> Bool
    let dropped: @Sendable (DeliveryEvent) -> Void

    func record(_ event: DeliveryEvent) {
        if !offer(event) { dropped(event) }
    }
}

/// Opaque identity carried on the application payload. Reconstructing it from
/// a plan, address or projected code would accidentally bridge a missing link.
public struct DeliveryMessage: Sendable, Equatable {
    fileprivate let envelope: DeliveryEnvelope?

    /// No identity survived this boundary. A read of this token emits no facts.
    public static let unlinked = Self(envelope: nil)
}

/// One caller's intended job. Each send creates a fresh call, even when the
/// same recording is shared by several tasks. The application owns buffering.
public struct DeliveryRecording: Sendable {
    private struct Caller: Sendable {
        let run, operation, job: UUID
        let sink: DeliverySink
    }

    private let caller: Caller?

    /// Use a bounded local offer. Returning false reports exactly this failed
    /// offer through dropped and never changes the result of a send.
    public init(run: UUID, operation: UUID, job: UUID,
                offer: @escaping @Sendable (DeliveryEvent) -> Bool,
                dropped: @escaping @Sendable (DeliveryEvent) -> Void) {
        let sink = DeliverySink(offer: offer, dropped: dropped)
        caller = Caller(run: run, operation: operation, job: job, sink: sink)
    }

    private init() { caller = nil }

    /// Skip all projections, allocations of observation identities and callbacks.
    public static let disabled = Self()

    /// Place this token on the actual payload at binding. Carry it through
    /// queueing and reconstruction. Use .unlinked if the token is lost.
    public func message(dispatch: UUID, address: UUID, generation: Int) -> DeliveryMessage {
        guard let caller else { return .unlinked }
        let envelope = DeliveryEnvelope(run: caller.run, operation: caller.operation, dispatch: dispatch,
                                        address: address, generation: generation)
        return DeliveryMessage(envelope: envelope)
    }

    /// Decide, bind and send exactly once. The caller link precedes binding.
    /// Read the token back from the actual argument, including a misrouted key.
    /// A true return describes acceptance by the sender only.
    @discardableResult
    public func send<Decision, Input>(
        decide: () throws -> Decision,
        bind: (Decision) throws -> Input,
        decision: (Decision) -> UInt32,
        input: (Input) -> UInt32,
        message: (Input) -> DeliveryMessage,
        consume: (Input) throws -> Bool
    ) rethrows -> Bool {
        guard let caller else { return try consume(bind(decide())) }

        return try DecisionFlow.recording(
            operationID: caller.operation, decide: decide, bind: bind, consume: consume,
            decision: decision, input: input,
            caller: { choice in
                caller.sink.record(.caller(run: caller.run, job: caller.job, choice: choice))
            },
            offering: { actual, argument in
                if let envelope = message(actual).envelope {
                    caller.sink.record(.offer(argument: argument, message: envelope))
                }
            },
            sample: { caller.sink.record(.sample(run: caller.run, $0)) })
    }

    /// Call when the queue actually removes an accepted message without reading it.
    public func discard(_ message: DeliveryMessage) {
        guard let envelope = message.envelope else { return }
        caller?.sink.record(.discard(envelope))
    }

    /// Call immediately after dequeue and before filtering. A consumer may
    /// use a different recorder. The carried message supplies the source scope.
    public func read(_ message: DeliveryMessage, code: @autoclosure () -> UInt32) -> DeliveryRead {
        guard let caller, let message = message.envelope else { return .unlinked }
        let read = DeliveryID(run: message.run, operation: message.operation, id: UUID())
        caller.sink.record(.read(message, id: read, code: code()))
        return DeliveryRead(id: read, sink: caller.sink)
    }
}

/// Keep the read with deferred work. The same read may lead to several
/// actual calls. Each call to enter allocates a distinct invocation.
public struct DeliveryRead: Sendable {
    private let link: (id: DeliveryID, sink: DeliverySink)?

    public static let unlinked = Self()
    private init() { link = nil }

    fileprivate init(id: DeliveryID, sink: DeliverySink) { link = (id, sink) }

    /// A filter stopped this message before handler entry.
    public func filter() {
        guard let link else { return }
        link.sink.record(.filter(read: link.id))
    }

    /// Record the receiving object's identity and actual argument before its guard.
    public func enter(receiver: UUID, code: @autoclosure () -> UInt32) -> DeliveryInvocation {
        guard let link else { return .unlinked }
        let invocation = DeliveryID(run: link.id.run, operation: link.id.operation, id: UUID())
        link.sink.record(.entry(read: link.id, invocation: invocation, receiver: receiver, code: code()))
        return DeliveryInvocation(id: invocation, sink: link.sink)
    }
}

/// A handle to one execution. Report the branch that actually ran.
public struct DeliveryInvocation: Sendable {
    private let link: (id: DeliveryID, sink: DeliverySink)?

    public static let unlinked = Self()
    private init() { link = nil }

    fileprivate init(id: DeliveryID, sink: DeliverySink) { link = (id, sink) }

    /// Record an actual refusal by this invocation's guard.
    public func refuse() {
        guard let link else { return }
        link.sink.record(.refusal(invocation: link.id))
    }

    /// Record the effect after it has executed.
    public func write() {
        guard let link else { return }
        link.sink.record(.write(invocation: link.id))
    }
}
