import Foundation
import SpecLink
import Synchronization

private enum Mode: String { case correct, masked, gap, off, direct, refused, standard, choice, output }
private enum Failure: String, Error { case unavailable, invalidArguments }
private enum Result { case printed(Mark), refused(Failure) }

enum Witness {
    // A fresh process runs each case, including disabled recording and the direct control.
    static let received = Mutex([Service]())
    static let label = Mutex(Mark.standard)
    static let writes = Mutex(0)
    static let projections = Mutex(0)
    static let reads = Mutex(0)
}

private struct DefaultTemplates: TemplateReading {
    func load(for service: Service) -> Template {
        Witness.reads.withLock { $0 += 1 }
        return Template(substitute: nil, override: nil)
    }
}

// A second implementation can mask a substitution or refuse to provide a job.
private struct RemoteTemplates: TemplateReading {
    let mode: Mode
    func load(for service: Service) throws -> Template {
        Witness.reads.withLock { $0 += 1 }
        guard mode != .refused else { throw Failure.unavailable }
        if mode == .output { return Template(substitute: nil, override: .standard) }
        return Template(substitute: .standard, override: service)
    }
}

private struct Catalog: Decodable {
    struct Identity: Decodable { let id, feature, version, digest: String }
    let passport: Identity
}

private struct Order: Decodable {
    let priority: Bool
    let pieces: Int
}

private struct Request: Decodable {
    let operationID: UUID
    let artifactDigest, revision: String
}

@main
enum Run {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 3, let mode = Mode(rawValue: args[1]) else { throw Failure.invalidArguments }
        let root = URL(fileURLWithPath: args[2])
        let request = try JSONDecoder().decode(Request.self, from: Data(contentsOf: root.appendingPathComponent("request.json")))
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: root
            .deletingLastPathComponent().appendingPathComponent("Catalog.json")))
        let reader: any TemplateReading = switch mode {
        case .masked, .refused, .output: RemoteTemplates(mode: mode)
        default: DefaultTemplates()
        }
        let flow = try DispatchSpecFlow(.init(templates: reader))
        let drops = Mutex(0)
        let samples = Mutex([DecisionSample]())
        let recording = DispatchSpecFlow.Recording.recording(operationID: request.operationID, offer: { sample in
            if mode == .gap, case .input = sample.point.link { return false }
            samples.withLock { $0.append(sample) }
            return true
        }, dropped: { point in
            guard mode == .gap, case .input = point.link else { preconditionFailure("Unexpected drop") }
            drops.withLock { $0 += 1 }
        })

        let order = try JSONDecoder().decode(Order.self, from: Data(contentsOf: root.appendingPathComponent("order.json")))
        let input = FlowRequest(priority: order.priority, pieces: order.pieces)
        let result: Result
        do {
            if mode == .direct {
                let binding = DispatchSpecFlow.Binding(deps: .init(templates: reader))
                result = .printed(printMark(renderLabel(try binding(chooseService(input)))))
            } else {
                result = .printed(try flow.observe(input, recording: mode == .off ? .disabled : recording))
            }
        } catch let error as Failure where error == .unavailable {
            result = .refused(error)
        }
        let captures = samples.withLock { $0 }
        let received = Witness.received.withLock { $0 }
        var summary: [String: Any] = [:]
        let printed: String
        switch result {
        case let .printed(mark):
            precondition(Witness.label.withLock { $0 } == mark)
            precondition(received == (mode == .masked || mode == .choice || mode == .standard ? [.standard] : [.express]))
            printed = mark == .express ? "EXPRESS" : "STANDARD"
        case let .refused(error):
            summary["failure"] = error.rawValue
            precondition(mode == .refused && received.isEmpty && Witness.label.withLock { $0 } == .standard)
            printed = "refused"
        }
        precondition(Witness.reads.withLock { $0 } == 1)
        if mode == .off || mode == .direct {
            precondition(captures.isEmpty && Witness.projections.withLock { $0 } == 0)
        }
        if mode == .refused {
            precondition(captures.count == 1 && Witness.projections.withLock { $0 } == 0)
        }
        for sample in captures {
            if case .input = sample.point.link, received.map(\.rawValue) != [sample.code] {
                FileHandle.standardError.write(Data("invalidProjection: differs from renderer entry\n".utf8))
                exit(2)
            }
            try write(sample, flow: flow, request: request, identity: catalog.passport, root: root)
        }
        let effects: [String: Any] = ["reads": Witness.reads.withLock { $0 },
                                      "renders": received.count, "writes": Witness.writes.withLock { $0 },
                                      "label": Witness.label.withLock { $0 } == .express ? "EXPRESS" : "STANDARD"]
        try JSONSerialization.data(withJSONObject: effects, options: [.sortedKeys])
            .write(to: root.appendingPathComponent("effects.json"), options: .withoutOverwriting)
        summary["result"] = printed
        summary["droppedInputs"] = drops.withLock { $0 }
        summary["catalogDigest"] = DispatchSpec.selection.catalogDigest
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: summary, options: [.sortedKeys]))
    }
}

// Local transport and client vocabulary. The adapter supplies all role and link data.
private func write(_ sample: DecisionSample, flow: DispatchSpecFlow, request: Request,
                   identity: Catalog.Identity, root: URL) throws {
    let row = flow.fields(for: sample)
    precondition(row.operationID == request.operationID)
    var attributes = row.links
    attributes["trace_sequence"] = String(row.sequence)
    switch sample.point.link {
    case .decision, .input:
        guard let value = Service(rawValue: sample.code) else { preconditionFailure("Unknown service") }
        attributes[row.field] = value == .express ? "express" : "standard"
    case .output:
        guard let value = Mark(rawValue: sample.code) else { preconditionFailure("Unknown mark") }
        attributes[row.field] = value == .express ? "EXPRESS" : "STANDARD"
    }
    let envelope: [String: Any] = [
        "artifact_kind": "feature_observation", "schema_version": 1,
        "event_name": "fp.feature.code_path.executed", "implementation_element_id": row.element,
        "feature_passport": ["passport_id": identity.id, "feature_id": identity.feature,
                              "version": identity.version, "digest": identity.digest, "probe_id": row.probe],
        "delivery": ["environment": "local", "platform": "swift-client",
                     "git_sha": request.revision, "artifact_digest": request.artifactDigest],
        "runtime": ["operation_id": row.operationID.uuidString,
                    "invocation_id": "\(row.callID.uuidString)-\(row.sequence)"],
        "integrity": ["event_id": row.eventID, "idempotency_key": row.eventID],
        "observation": ["occurred_at": Date().ISO8601Format(), "result": "success", "attributes": attributes]
    ]
    let bytes = try JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys])
    try bytes.write(to: root.appendingPathComponent("events/event-\(row.sequence).json"), options: .withoutOverwriting)
}
