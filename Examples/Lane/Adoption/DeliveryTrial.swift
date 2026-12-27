import Foundation
import SpecLinkRuntime

/// A kiosk sends a lane number to a display through a one-slot queue.
@main
enum DeliveryTrial {
    struct Ticket: Sendable {
        let lane: UInt32
        let message: DeliveryMessage
    }

    struct Display {
        let id: UUID
        var lanes = [UInt32]()

        mutating func receive(_ ticket: Ticket, recording: DeliveryRecording, carry: Bool) {
            let read = recording.read(ticket.message, code: ticket.lane)
            // A reconstructed lane value cannot restore a lost read reference.
            apply(ticket.lane, read: carry ? read : .unlinked)
        }

        mutating func apply(_ lane: UInt32, read: DeliveryRead) {
            let invocation = read.enter(receiver: id, code: lane)
            lanes.append(lane)
            invocation.write()
        }
    }

    static func chooseLane() -> UInt32 { 2 }

    static func main() async throws {
        let args = CommandLine.arguments
        let ids = args.dropFirst(3).compactMap(UUID.init(uuidString:))
        guard args.count == 9, ids.count == 6, ["carry", "lose", "overflow"].contains(args[1]) else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        // The eighth observation is the write. A full recorder cannot undo it.
        let capacity = args[1] == "overflow" ? 7 : 8
        let tape = AsyncStream<DeliveryEvent>.makeStream(bufferingPolicy: .bufferingOldest(capacity))
        let recording = DeliveryRecording(run: ids[0], operation: ids[1], job: ids[2], offer: {
            if case .enqueued = tape.continuation.yield($0) { return true }
            return false
        }, dropped: { _ in })
        let queue = AsyncStream<Ticket>.makeStream(bufferingPolicy: .bufferingOldest(1))
        let accepted = recording.send(
            decide: chooseLane,
            bind: { Ticket(lane: $0, message: recording.message(dispatch: ids[3], address: ids[4], generation: 1)) },
            decision: { $0 }, input: { $0.lane }, message: { $0.message },
            consume: { ticket in
                if case .enqueued = queue.continuation.yield(ticket) { return true }
                return false
            })
        queue.continuation.finish()

        var display = Display(id: ids[5])
        for await ticket in queue.stream {
            display.receive(ticket, recording: recording, carry: args[1] != "lose")
        }
        tape.continuation.finish()
        var events = [DeliveryEvent]()
        for await event in tape.stream { events.append(event) }
        let bytes = try JSONEncoder().encode(DeliveryJournal(events: events))
        try bytes.write(to: URL(fileURLWithPath: args[2]))
        print("accepted=\(accepted) displayed=\(display.lanes)")
    }
}
