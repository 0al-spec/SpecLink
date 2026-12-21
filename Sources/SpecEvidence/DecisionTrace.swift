import CatalogModel
import FeaturePassport
import Foundation

public struct MissingDecisionEvidence: Error, CustomStringConvertible {
    public let description: String

    init(_ item: String) { description = "missing_evidence: \(item)" }
}

public typealias MissingSelectionEvidence = MissingDecisionEvidence

/// Additional delivery dimensions for profiles with a pinned run environment.
/// The artifact digest and source revision are already checked separately.
public struct DecisionDelivery: Codable, Equatable, Sendable {
    public let environment, platform: String
    public let releaseID, buildNumber: String?

    public init(environment: String, platform: String, releaseID: String? = nil, buildNumber: String? = nil) {
        self.environment = environment
        self.platform = platform
        self.releaseID = releaseID
        self.buildNumber = buildNumber
    }

    func check(_ actual: RuntimeObservation.Delivery) throws {
        guard environment == actual.environment, platform == actual.platform,
              releaseID == actual.releaseID, buildNumber == actual.buildNumber else {
            throw Catalog.Problem("delivery mismatch")
        }
    }
}

/// These checks work on original FeaturePassport envelopes, independently of
/// the application, catalog format and the rule used to choose a result.
struct ObservationContext {
    let operationID, artifactDigest, revision: String
    let delivery: DecisionDelivery?

    func read(_ observations: [Data], passport: Data) throws -> [ObservedEvent] {
        let digest = Catalog.sha256(passport)
        let evaluator = RuntimeObservationEvaluator()
        return try observations.map { bytes in
            let packet = try CheckedJSON.decode(RuntimeObservation.self, from: bytes)
            let evaluation = try evaluator.evaluate(passportData: passport, passportDigest: digest,
                                                    observationData: bytes)
            guard evaluation.matched, evaluation.verdict == .matchedUntrusted else {
                throw Catalog.Problem(evaluation.issues.first?.message ?? "Unmatched passport observation")
            }
            try check(packet)
            return ObservedEvent(packet: packet, digest: Catalog.sha256(bytes), verdict: evaluation.verdict)
        }
    }

    private func check(_ event: RuntimeObservation) throws {
        guard event.runtime?.operationID == operationID else { throw Catalog.Problem("operation_id mismatch") }
        guard event.delivery.artifactDigest == artifactDigest else { throw Catalog.Problem("artifact_digest mismatch") }
        guard event.delivery.gitSHA == revision else { throw Catalog.Problem("git_sha mismatch") }
        try delivery?.check(event.delivery)
    }
}

public struct DecisionEvent: Encodable, Equatable, Sendable {
    public let sequence: Int
    public let probe, element, eventID, invocationID, digest: String
}

struct ObservedEvent {
    let packet: RuntimeObservation
    let digest: String
    let verdict: RuntimeEvaluation.Verdict

    func required(_ key: String) throws -> String {
        guard let value = packet.observation.attributes[key] else {
            throw MissingDecisionEvidence("\(key) for \(packet.featurePassport.probeID)")
        }
        return value
    }

    func require(_ key: String, equals expected: String) throws {
        let actual = try required(key)
        guard actual == expected else {
            throw Catalog.Problem("\(key) mismatch for \(packet.featurePassport.probeID): expected \(expected), got \(actual)")
        }
    }
}

/// Exactly one operation, with one event per invocation in producer order.
/// No assumption about how many inputs the application considered.
struct DecisionTrace {
    struct Entry {
        let observed: ObservedEvent
        let identity: DecisionEvent
    }

    private let bySequence: [Int: Entry]

    init(_ events: [ObservedEvent], count: Int) throws {
        guard count > 0 else { throw Catalog.Problem("Expected a nonempty trace plan") }
        var indexed: [Int: Entry] = [:]
        var eventIDs = Set<String>()
        var invocations = Set<String>()
        var keys = Set<String>()
        for event in events {
            let packet = event.packet
            let number = try event.required("trace_sequence")
            guard let sequence = Int(number), String(sequence) == number, (1...count).contains(sequence),
                  indexed[sequence] == nil else {
                throw Catalog.Problem("Unexpected or duplicate trace_sequence \(number)")
            }
            guard packet.delivery == events.first?.packet.delivery,
                  packet.runtime?.operationID == events.first?.packet.runtime?.operationID,
                  packet.runtime?.sessionID == events.first?.packet.runtime?.sessionID,
                  packet.runtime?.userHash == events.first?.packet.runtime?.userHash else {
                throw Catalog.Problem("Mixed delivery or runtime context at trace_sequence \(number)")
            }
            guard let element = packet.implementationElementID, present(element),
                  let invocation = packet.runtime?.invocationID, present(invocation),
                  present(packet.integrity.eventID), present(packet.integrity.idempotencyKey),
                  invocations.insert(invocation).inserted,
                  eventIDs.insert(packet.integrity.eventID).inserted,
                  keys.insert(packet.integrity.idempotencyKey).inserted else {
                throw Catalog.Problem("Missing or reused event identity at trace_sequence \(number)")
            }
            guard packet.observation.result == .success else {
                throw Catalog.Problem("Unsuccessful observation at trace_sequence \(number)")
            }
            let identity = DecisionEvent(sequence: sequence, probe: packet.featurePassport.probeID,
                                         element: element,
                                         eventID: packet.integrity.eventID, invocationID: invocation,
                                         digest: event.digest)
            indexed[sequence] = Entry(observed: event, identity: identity)
        }
        bySequence = indexed
    }

    func event(_ sequence: Int, element: String, probe: String) throws -> Entry {
        guard let event = try available(sequence, element: element, probe: probe) else {
            throw MissingDecisionEvidence("trace_sequence \(sequence) for \(element) (\(probe))")
        }
        return event
    }

    func available(_ sequence: Int, element: String, probe: String) throws -> Entry? {
        guard let event = bySequence[sequence] else { return nil }
        guard event.identity.element == element, event.identity.probe == probe else {
            throw Catalog.Problem("Expected \(element) (\(probe)) at trace_sequence \(sequence)")
        }
        return event
    }

    /// A profile chooses where this consecutive sequence starts and which
    /// attributes carry links. Every lookup stays within this operation.
    func use(_ plan: DecisionUsePlan, startingAt sequence: Int, links: DecisionUsePlan.Links) throws
        -> (decision: Entry, input: Entry, output: Entry) {
        func read(_ role: DecisionUsePlan.Role, at index: Int) throws -> Entry {
            try event(index, element: role.element_id, probe: role.probe_id)
        }
        let decision = try read(plan.decision, at: sequence)
        let input = try read(plan.consumer, at: sequence + 1)
        try input.observed.require(links.input, equals: decision.identity.eventID)
        let output = try read(plan.output, at: sequence + 2)
        try output.observed.require(links.output, equals: input.identity.eventID)
        return (decision, input, output)
    }
}

private func present(_ value: String) -> Bool {
    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}
