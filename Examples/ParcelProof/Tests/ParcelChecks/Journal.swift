import Foundation
import SpecLink
import Synchronization
@testable import ParcelKit

enum Mode: String, CaseIterable { case record, loseArgument, disabled }

enum RunOutcome: Equatable { case refused, printed(Mark) }

struct Finding: Equatable, Codable {
    let choice, transfer, first: String
}

final class Journal: Sendable {
    let operation = UUID()
    let samples = Mutex([DecisionSample]())
    let dropped = Mutex([DecisionPoint]())
    let inputWitness = Mutex([Service]())
    let reads = Mutex(0)
    let projections = Mutex(0)

    func recording(_ mode: Mode) -> DispatchSpecFlow.Recording {
        guard mode != .disabled else { return .disabled }
        return .recording(operationID: operation, offer: { [self] sample in
            if mode == .loseArgument, case .input = sample.point.link { return false }
            samples.withLock { $0.append(sample) }
            return true
        }, dropped: { [self] point in dropped.withLock { $0.append(point) } })
    }

    func explain(expected: Service, outcome: RunOutcome) -> Finding {
        let rows = samples.withLock { $0 }
        let seen = inputWitness.withLock { $0 }
        let start = Finding(choice: "unknown", transfer: "missing_evidence", first: "decision")
        guard let chosen = rows.first, case let .decision(choice) = chosen.point.link,
              choice.operationID == operation, let service = Service(rawValue: chosen.code) else { return start }
        let rule = expected == service ? "met" : "violated"
        func finding(_ state: String, _ where_: String) -> Finding {
            Finding(choice: rule, transfer: state, first: where_)
        }
        let gaps = dropped.withLock { $0 }
        guard case let .printed(returned) = outcome else {
            guard reads.withLock({ $0 }) == 1, seen.isEmpty, rows.count == 1, gaps.isEmpty else {
                return finding("missing_evidence", "binding")
            }
            return finding("refused", "binding")
        }
        // A dropped point carries identity, never the value that was lost.
        if !gaps.isEmpty {
            guard gaps.count == 1, case .input = gaps[0].link,
                  rows.count == 2, case .output = rows[1].point.link,
                  gaps[0].follows(chosen.point), rows[1].point.follows(gaps[0]),
                  rows[1].code == returned.rawValue else { return finding("broken_chain", "links") }
            return finding("missing_evidence", "consumer_input")
        }
        guard rows.count == 3, case .input = rows[1].point.link,
              rows[1].point.follows(chosen.point), case .output = rows[2].point.link,
              rows[2].point.follows(rows[1].point), returned.rawValue == rows[2].code else {
            return finding("broken_chain", "links")
        }
        guard let input = Service(rawValue: rows[1].code), seen == [input] else {
            return finding("untrusted_projection", "consumer_input")
        }
        if input != service { return finding("inconsistent", "consumer_input") }
        let target: Mark = service == .express ? .express : .standard
        return target == returned ? finding("consistent", "none") : finding("inconsistent", "output")
    }

    func describe(trial: String, mode: Mode, outcome: RunOutcome, finding: Finding) throws {
        struct Link: Encodable {
            let role: String
            let operation, call, event: UUID
            let after: [UUID]
            let codes: [UInt32]
        }
        struct Receipt: Encodable {
            let trial, mode, outcome: String
            let operation: UUID
            let samples, dropped: [Link]
            let source, criterion, binding, catalog, test: String
            let received: [UInt32]
            let finding: Finding
        }
        func describe(_ point: DecisionPoint, _ codes: [UInt32]) -> Link {
            func link<T>(_ role: String, _ ref: DecisionReference<T>, after: [UUID]) -> Link {
                Link(role: role, operation: ref.operationID, call: ref.callID, event: ref.eventID,
                     after: after, codes: codes)
            }
            switch point.link {
            case let .decision(ref): return link("decision", ref, after: [])
            case let .input(ref, after: choice): return link("input", ref, after: [choice.eventID])
            case let .output(ref, after: argument): return link("output", ref, after: [argument.eventID])
            }
        }
        let links = samples.withLock { rows in rows.map { describe($0.point, [$0.code]) } }
        let losses = dropped.withLock { rows in rows.map { describe($0, []) } }
        let received = inputWitness.withLock { $0.map(\.rawValue) }
        let receipt = Receipt(trial: trial, mode: mode.rawValue, outcome: String(describing: outcome),
                              operation: operation, samples: links, dropped: losses,
                              source: ParcelProof.criterion.revision, criterion: ParcelProof.criterion.pointer,
                              binding: ParcelProof.criterion.binding, catalog: ParcelProof.test.catalogDigest,
                              test: ParcelProof.criterion.test, received: received, finding: finding)
        print("HANDOFF|" + String(decoding: try JSONEncoder().encode(receipt), as: UTF8.self))
    }
}
