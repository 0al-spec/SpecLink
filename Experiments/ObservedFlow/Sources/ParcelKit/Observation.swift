import CryptoKit
import Foundation
import SpecLink

@freestanding(expression)
macro observed<C, Q, D: RawRepresentable<UInt32>, B, I, H, O: RawRepresentable<UInt32>>(
    _ catalog: C.Type,
    decision: @Sendable (Q) -> D,
    bind: @Sendable (B) -> (D) throws -> I,
    consumer: @Sendable (I) -> H,
    output: @Sendable (H) -> O,
    input: KeyPath<I, D> & Sendable
) -> ObservedFlow<Q, D, B, I, H, O> =
    #externalMacro(module: "ObservationMacros", type: "Observed")

enum Recording {
    case disabled
    case recording(operationID: UUID, offer: @Sendable (DecisionSample) -> Bool,
                   dropped: @Sendable (DecisionPoint) -> Void)
}

// All edges are inferred together. The macro supplies the invocation, including both runtime calls.
struct ObservedFlow<Q, D, B, I, H, O>: Sendable {
    let decision: @Sendable (Q) -> D
    let bind: @Sendable (B) -> (D) throws -> I
    let consumer: @Sendable (I) -> H
    let output: @Sendable (H) -> O
    let input: KeyPath<I, D> & Sendable
    let roles: Roles
    let invoke: @Sendable (Self, Q, B, Recording) throws -> O

    func observe(_ request: Q, using owner: B, recording: Recording = .disabled) throws -> O {
        try invoke(self, request, owner, recording)
    }

    // Supplies contextual types to the recording initializer in the expansion.
    func record(_ policy: Recording, make: (UUID, @escaping @Sendable (DecisionSample) -> Bool,
                @escaping @Sendable (DecisionPoint) -> Void) -> DecisionRecording<D, I, O>)
        -> DecisionRecording<D, I, O>? {
        switch policy {
        case .disabled: nil
        case let .recording(id, offer, dropped): make(id, offer, dropped)
        }
    }
}

// Local envelope adapter. Link names are looked up in the validated fixture mapping.
struct Roles: Sendable {
    let decision: SpecRole<DecisionPoint.Choice>
    let consumer: SpecRole<DecisionPoint.Argument>
    let output: SpecRole<DecisionPoint.Result>

    init(_ decision: SpecRole<DecisionPoint.Choice>, _ consumer: SpecRole<DecisionPoint.Argument>,
         _ output: SpecRole<DecisionPoint.Result>) {
        self.decision = decision
        self.consumer = consumer
        self.output = output
    }

    struct Links: Decodable { let inputLink, outputLink: String }
    struct Mapping: Decodable { let client: Links }
    struct Catalog: Decodable {
        struct Client: Decodable { let mappingDigest: String }
        let client: Client
    }

    enum Drift: Error { case staleCatalog, staleMapping }

    func checkedLinks(catalog: Data, root: URL) throws -> Links {
        func digest(_ data: Data) -> String {
            "sha256:" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        }
        let stamp = digest(catalog)
        guard [decision.catalogDigest, consumer.catalogDigest, output.catalogDigest].allSatisfy({ $0 == stamp })
        else { throw Drift.staleCatalog }
        let identity = try JSONDecoder().decode(Catalog.self, from: catalog)
        let mapping = try Data(contentsOf: root.appendingPathComponent("inputs/mapping.json"))
        guard digest(mapping) == identity.client.mappingDigest else { throw Drift.staleMapping }
        return try JSONDecoder().decode(Mapping.self, from: mapping).client
    }

    struct Row {
        let element, probe, field: String
        let sequence: Int
        let links: [String: String]
        let eventID: String
        let operationID, callID: UUID
    }

    func fields(for sample: DecisionSample, links: Links) -> Row {
        func row<S>(_ role: SpecRole<S>, _ ref: DecisionReference<S>,
                    _ sequence: Int, _ links: [String: String]) -> Row {
            Row(element: role.elementID, probe: role.probeID, field: role.field, sequence: sequence,
                links: links, eventID: role.eventID(for: ref), operationID: ref.operationID, callID: ref.callID)
        }
        switch sample.point.link {
        case let .decision(ref):
            return row(decision, ref, 1, [:])
        case let .input(ref, after: parent):
            return row(consumer, ref, 2, [links.inputLink: decision.eventID(for: parent)])
        case let .output(ref, after: parent):
            return row(output, ref, 3, [links.outputLink: consumer.eventID(for: parent)])
        }
    }
}
