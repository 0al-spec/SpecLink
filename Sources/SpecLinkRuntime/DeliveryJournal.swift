import Foundation

/// A detached copy of an event identity. Decoding a journal cannot produce a
/// live DecisionReference or extend a running call. Stages remain distinct.
public struct DeliveryReference<Stage>: Equatable, Hashable, Codable, Sendable {
    public let operationID, callID, eventID: UUID

    init(_ reference: DecisionReference<Stage>) {
        operationID = reference.operationID
        callID = reference.callID
        eventID = reference.eventID
    }
}

/// Each fact retains the actual parent reference even when its sample was lost.
public struct DeliverySample: Equatable, Codable, Sendable {
    public struct Point: Equatable, Codable, Sendable {
        public enum Link: Equatable, Codable, Sendable {
            case decision(DeliveryReference<DecisionPoint.Choice>)
            case input(DeliveryReference<DecisionPoint.Argument>, after: DeliveryReference<DecisionPoint.Choice>)
            case output(DeliveryReference<DecisionPoint.Result>, after: DeliveryReference<DecisionPoint.Argument>)
        }

        public let link: Link

        public func follows(_ earlier: Self) -> Bool {
            switch (link, earlier.link) {
            case let (.input(_, after: reference), .decision(parent)): reference == parent
            case let (.output(_, after: reference), .input(parent, after: _)): reference == parent
            default: false
            }
        }
    }

    public let point: Point
    public let code: UInt32

    init(_ sample: DecisionSample) {
        code = sample.code
        switch sample.point.link {
        case .decision(let choice):
            point = .init(link: .decision(.init(choice)))
        case .input(let argument, let choice):
            point = .init(link: .input(.init(argument), after: .init(choice)))
        case .output(let result, let argument):
            point = .init(link: .output(.init(result), after: .init(argument)))
        }
    }
}

/// Detached metadata from the offered or received message. This value can
/// be archived but cannot be used as a live delivery token.
public struct DeliveryEnvelope: Equatable, Sendable, Codable {
    public let run, operation, dispatch, address: UUID
    public let generation: Int

    public init(run: UUID, operation: UUID, dispatch: UUID, address: UUID, generation: Int) {
        self.run = run
        self.operation = operation
        self.dispatch = dispatch
        self.address = address
        self.generation = generation
    }
}

/// A scoped identity for an actual read or a single handler invocation.
public struct DeliveryID: Hashable, Codable, Sendable {
    public let run, operation, id: UUID

    public init(run: UUID, operation: UUID, id: UUID) {
        self.run = run
        self.operation = operation
        self.id = id
    }
}

/// A local observation. The journal contains IDs and projected codes only.
/// Archive it privately. The host decides which facts may leave that scope.
public enum DeliveryEvent: Equatable, Codable, Sendable {
    case caller(run: UUID, job: UUID, choice: DeliveryReference<DecisionPoint.Choice>)
    case sample(run: UUID, DeliverySample)
    case offer(argument: DeliveryReference<DecisionPoint.Argument>, message: DeliveryEnvelope)
    case discard(DeliveryEnvelope)
    case read(DeliveryEnvelope, id: DeliveryID, code: UInt32)
    case filter(read: DeliveryID)
    case entry(read: DeliveryID, invocation: DeliveryID, receiver: UUID, code: UInt32)
    case refusal(invocation: DeliveryID)
    case write(invocation: DeliveryID)

    public static func caller(run: UUID, job: UUID, choice: DecisionReference<DecisionPoint.Choice>) -> Self {
        .caller(run: run, job: job, choice: DeliveryReference(choice))
    }

    public static func sample(run: UUID, _ sample: DecisionSample) -> Self {
        .sample(run: run, DeliverySample(sample))
    }

    public static func offer(argument: DecisionReference<DecisionPoint.Argument>, message: DeliveryEnvelope) -> Self {
        .offer(argument: DeliveryReference(argument), message: message)
    }
}

/// An ordered snapshot for handing an application-owned buffer to a host.
/// A missing observation stays missing. Decoding performs no inference.
public struct DeliveryJournal: Equatable, Codable, Sendable {
    public let events: [DeliveryEvent]

    public init(events: [DeliveryEvent]) { self.events = events }

    private enum CodingKeys: CodingKey { case schema, events }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        guard try fields.decode(Int.self, forKey: .schema) == 1 else {
            throw DecodingError.dataCorruptedError(forKey: .schema, in: fields,
                                                   debugDescription: "Unsupported delivery journal schema")
        }
        events = try fields.decode([DeliveryEvent].self, forKey: .events)
        try validateReferences()
    }

    public func encode(to encoder: any Encoder) throws {
        try validateReferences()
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(1, forKey: .schema)
        try fields.encode(events, forKey: .events)
    }
}

/// One live call can issue at most one identity at each boundary. A referenced
/// parent reserves its position even if the parent sample never reached disk.
private struct DeliveryReferences {
    private struct Slot: Hashable {
        let call: UUID
        let stage: ObjectIdentifier
    }

    private var operations: [UUID: UUID] = [:]
    private var positions: [UUID: Slot] = [:]
    private var identities: [Slot: UUID] = [:]

    private mutating func check<Stage>(_ reference: DeliveryReference<Stage>) -> Bool {
        let slot = Slot(call: reference.callID, stage: ObjectIdentifier(Stage.self))
        let event = reference.eventID
        if let prior = operations[slot.call], prior != reference.operationID { return false }
        if let prior = positions[event], prior != slot { return false }
        if let prior = identities[slot], prior != event { return false }
        operations[slot.call] = reference.operationID
        positions[event] = slot
        identities[slot] = event
        return true
    }

    mutating func accepts(_ event: DeliveryEvent) -> Bool {
        switch event {
        case .caller(_, _, let choice): return check(choice)
        case .offer(let argument, _): return check(argument)
        case .sample(_, let sample):
            switch sample.point.link {
            case .decision(let choice): return check(choice)
            case .input(let argument, let choice):
                return argument.callID == choice.callID && check(choice) && check(argument)
            case .output(let result, let argument):
                return result.callID == argument.callID && check(argument) && check(result)
            }
        default: return true
        }
    }
}

extension DeliveryJournal {
    /// Check runtime reference structure even for an in-memory snapshot.
    /// Foreign offers and receiver mismatches remain observations for review.
    public func validateReferences() throws {
        var references = DeliveryReferences()
        for event in events where !references.accepts(event) {
            throw InvalidReference()
        }
    }

    private struct InvalidReference: Error {}
}
