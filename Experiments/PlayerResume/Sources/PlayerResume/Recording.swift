import Foundation
import SpecLinkRuntime
import SpecLinkTrace
import os

/// Serialize only the links in the synthetic process, straight from the accepted offers.
struct Sample: Encodable {
    let operation, call, event: UUID
    let after: UUID?
    let point: String
    let code: UInt32

    init(_ sample: DecisionSample) {
        code = sample.code
        switch sample.point.link {
        case let .decision(id):
            (operation, call, event) = (id.operationID, id.callID, id.eventID)
            (point, after) = ("decision", nil)
        case let .input(id, after: parent):
            (operation, call, event) = (id.operationID, id.callID, id.eventID)
            (point, after) = ("input", parent.eventID)
        case let .output(id, after: parent):
            (operation, call, event) = (id.operationID, id.callID, id.eventID)
            (point, after) = ("output", parent.eventID)
        }
    }
}

final class ResumeJournal: Sendable {
    private let buffer = OSAllocatedUnfairLock(initialState: [DecisionSample]())

    var sink: Journal {
        Journal(offer: { [buffer] sample in
            buffer.withLock { samples in
                guard samples.count < 3 else { return false }
                samples.append(sample)
                return true
            }
        }, dropped: { _ in preconditionFailure("More than one play in one resume") })
    }

    var samples: [Sample] { buffer.withLock { $0.map(Sample.init) } }
}
