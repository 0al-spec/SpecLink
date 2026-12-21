import Foundation
import ParcelKit
import SpecLink

private enum Trial: String, Sendable { case correct, masked, gap }
private struct Failure: Error { let message: String }

// The producer receives the operation identity and its own build digest.
// It never reads the reviewer's expected values.
private struct Request: Decodable {
    let operationID: UUID
    let artifactDigest: String
}

private struct Catalog: Decodable {
    struct Identity: Decodable { let id, feature, version, digest: String }
    struct Site: Decodable {
        struct Anchor: Decodable { let revision: String }
        let anchor: Anchor
    }
    let passport: Identity
    let sites: [Site]
}

private struct Capture: Sendable {
    let sample: DecisionSample
    let at: Date

    func write(to directory: URL, catalog: Catalog, request: Request) throws {
        func emit<Stage>(_ role: SpecRole<Stage>, _ reference: DecisionReference<Stage>,
                         sequence: Int, value: String, links: [String: String] = [:]) throws {
            guard reference.operationID == request.operationID, catalog.sites.count == 1 else {
                throw Failure(message: "Mismatched operation or site")
            }
            let event = role.eventID(for: reference)
            var attributes = links
            attributes["trace_sequence"] = String(sequence)
            attributes[role.field] = value
            let identity = catalog.passport
            let envelope: [String: Any] = [
                "artifact_kind": "feature_observation", "schema_version": 1,
                "event_name": "fp.feature.code_path.executed", "implementation_element_id": role.elementID,
                "feature_passport": ["passport_id": identity.id, "feature_id": identity.feature,
                                      "version": identity.version, "digest": identity.digest, "probe_id": role.probeID],
                "delivery": ["environment": "local", "platform": "swift-client",
                             "git_sha": catalog.sites[0].anchor.revision, "artifact_digest": request.artifactDigest],
                "runtime": ["operation_id": reference.operationID.uuidString,
                            "invocation_id": "\(reference.callID.uuidString)-\(sequence)"],
                "integrity": ["event_id": event, "idempotency_key": event],
                "observation": ["occurred_at": at.ISO8601Format(), "result": "success", "attributes": attributes]
            ]
            let bytes = try JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys])
            try bytes.write(to: directory.appendingPathComponent("event-\(sequence).json"), options: .withoutOverwriting)
        }

        switch sample.point.link {
        case let .decision(reference):
            try emit(DispatchSpec.decisionRole, reference, sequence: 1, value: serviceName())
        case let .input(reference, after: parent):
            try emit(DispatchSpec.consumerRole, reference, sequence: 2, value: serviceName(),
                     links: ["decision_event_id": DispatchSpec.decisionRole.eventID(for: parent)])
        case let .output(reference, after: parent):
            guard let mark = Mark(rawValue: sample.code) else { throw Failure(message: "Unknown printed code") }
            try emit(DispatchSpec.outputRole, reference, sequence: 3, value: mark.text,
                     links: ["consumer_event_id": DispatchSpec.consumerRole.eventID(for: parent)])
        }
    }

    private func serviceName() throws -> String {
        guard let service = Service(rawValue: sample.code) else { throw Failure(message: "Unknown service code") }
        return service == .express ? "express" : "standard"
    }
}

private extension Mark {
    var text: String { self == .express ? "EXPRESS" : "STANDARD" }
}

@main
enum Run {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count == 4, let mode = Trial(rawValue: args[1]) else {
            throw Failure(message: "Usage: parcel-run correct|masked|gap CATALOG OPERATION")
        }
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: URL(fileURLWithPath: args[2])))
        let root = URL(fileURLWithPath: args[3])
        let request = try JSONDecoder().decode(Request.self, from: Data(contentsOf: root.appendingPathComponent("request.json")))
        let directory = root.appendingPathComponent("events")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let buffer = AsyncStream<Capture>.makeStream(bufferingPolicy: .bufferingOldest(3))
        let dropped = AsyncStream<DecisionPoint>.makeStream(bufferingPolicy: .bufferingOldest(3))
        let recording = DecisionRecording<Service, PrintJob, Mark>(operationID: request.operationID,
            decision: { $0.rawValue }, input: { $0.service.rawValue }, output: { $0.rawValue },
            offer: { sample in
                if mode == .gap, case .input = sample.point.link { return false }
                if case .enqueued = buffer.continuation.yield(Capture(sample: sample, at: Date())) { return true }
                return false
            },
            dropped: { dropped.continuation.yield($0) })
        let plain = label(priority: true, substitute: mode == .masked)
        let observed = label(priority: true, substitute: mode == .masked, recording: recording)
        buffer.continuation.finish()
        dropped.continuation.finish()
        for await capture in buffer.stream {
            try capture.write(to: directory, catalog: catalog, request: request)
        }
        var inputDrops = 0
        for await point in dropped.stream {
            guard case .input = point.link else { throw Failure(message: "Unexpected dropped boundary") }
            inputDrops += 1
        }
        let result: [String: Any] = ["off": plain.text, "on": observed.text, "droppedInputs": inputDrops,
                                     "catalogDigest": DispatchSpec.selection.catalogDigest]
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]))
    }
}
