import Foundation
import SpecLink
import Testing

/// Only projected events enter the buffer. No delivery handle retains a payload.
private final class Mailbox: @unchecked Sendable {
    private let lock = NSLock()
    private var journal = [DeliveryEvent]()
    private var losses = [DeliveryEvent]()

    var events: [DeliveryEvent] { lock.withLock { journal } }
    var dropped: [DeliveryEvent] { lock.withLock { losses } }

    func recording(loseReturn: Bool = false) -> DeliveryRecording {
        .init(run: UUID(), operation: UUID(), job: UUID(), offer: { [self] event in
            if loseReturn, case .sample(_, let sample) = event, case .output = sample.point.link {
                return false
            }
            lock.withLock { journal.append(event) }
            return true
        }, dropped: { [self] event in lock.withLock { losses.append(event) } })
    }
}

private struct Packet: Sendable {
    let identity: DeliveryMessage
    let code: UInt32
    let secret = "payload never leaves the queue"
}

@Test
private func deliveryUsesTheActualArgumentAndSourceScope() throws {
    let log = Mailbox(), planned = UUID(), offered = UUID(), address = UUID(), actual = UUID()
    let producer = log.recording()
    let consumer = log.recording()
    let intended = producer.message(dispatch: planned, address: address, generation: 2)
    var received = DeliveryMessage.unlinked
    let accepted = try producer.send(decide: { 1 }, bind: { _ in
        let prefix = log.events
        try #require(prefix.count == 2)
        guard case .caller(_, _, let choice) = prefix[0],
              case .sample(_, let first) = prefix[1], case .decision(choice) = first.point.link else {
            Issue.record("The job must refer to the live decision before binding")
            return Packet(identity: .unlinked, code: 2)
        }
        let other = producer.message(dispatch: offered, address: address, generation: 2)
        return Packet(identity: other, code: 2)
    }, decision: { $0 }, input: { $0.code }, message: { $0.identity }, consume: { packet in
        received = packet.identity
        return true
    })
    #expect(accepted)
    #expect(received != intended)
    let read = consumer.read(received, code: 2)
    let invocation = read.enter(receiver: actual, code: 3)
    invocation.write()
    let events = log.events
    try #require(events.count == 8)
    guard case .offer(let argument, let envelope) = events[3],
          case .read(envelope, let id, 2) = events[5],
          case .entry(id, let entry, actual, 3) = events[6],
          case .write(entry) = events[7] else {
        Issue.record("Lost or replaced the identity from the queue")
        return
    }
    #expect(envelope.dispatch == offered)
    #expect(envelope.address == address)
    #expect(id.run == envelope.run)
    #expect(id.operation == argument.operationID)
    #expect(entry.operation == argument.operationID)
    let snapshot = DeliveryJournal(events: events)
    let bytes = try JSONEncoder().encode(snapshot)
    #expect(!String(decoding: bytes, as: UTF8.self).contains("payload never leaves the queue"))
    #expect(try JSONDecoder().decode(DeliveryJournal.self, from: bytes) == snapshot)
}

@Test
private func deliveryPreservesARealReturnDespiteLoss() throws {
    let log = Mailbox()
    let recording = log.recording(loseReturn: true)
    let token = recording.message(dispatch: UUID(), address: UUID(), generation: 1)
    let answer = recording.send(decide: { 7 }, bind: { _ in token },
                                decision: { $0 }, input: { _ in 7 }, message: { $0 }, consume: { _ in true })
    #expect(answer)
    recording.read(token, code: 7).enter(receiver: UUID(), code: 7).write()
    try #require(log.dropped.count == 1)
    if case .sample(_, let sample) = log.dropped[0], case .output = sample.point.link {
        #expect(sample.code == 1)
    } else { Issue.record("Expected exactly one lost return") }
    #expect(log.events.count == 7)
    let bytes = try JSONEncoder().encode(DeliveryJournal(events: log.events))
    #expect(try JSONDecoder().decode(DeliveryJournal.self, from: bytes).events == log.events)
}

@Test
private func disabledDeliveryAndLostTokensSkipProjections() {
    let log = Mailbox()
    let active = log.recording()
    let off = DeliveryRecording.disabled
    var order = [String]()
    func unexpected() -> UInt32 {
        Issue.record("Unexpected projection")
        return 1
    }
    let accepted = off.send(decide: { order.append("decide"); return 1 },
                            bind: { order.append("bind"); return $0 + 1 },
                            decision: { _ in unexpected() }, input: { _ in unexpected() },
                            message: { _ in Issue.record("Unexpected token lookup"); return .unlinked },
                            consume: { order.append("send"); return $0 == 2 })
    #expect(accepted)
    #expect(order == ["decide", "bind", "send"])
    let linked = active.message(dispatch: UUID(), address: UUID(), generation: 1)
    for read in [off.read(linked, code: unexpected()), active.read(.unlinked, code: unexpected()),
                 DeliveryRead.unlinked] {
        read.filter()
        let execution = read.enter(receiver: UUID(), code: unexpected())
        execution.refuse()
        execution.write()
    }
    #expect(off.message(dispatch: UUID(), address: UUID(), generation: 1) == .unlinked)
    active.discard(.unlinked)
    #expect(log.events.isEmpty)
}

@Test
private func deliverySeparatesConcurrentCallsOnOneRecorder() async throws {
    let log = Mailbox()
    let recorder = log.recording()
    let keys = (0..<16).map { _ in UUID() }
    await withTaskGroup(of: Void.self) { group in
        for key in keys {
            group.addTask {
                recorder.send(decide: { UInt32(1) }, bind: { _ in
                    recorder.message(dispatch: key, address: UUID(), generation: 17)
                }, decision: { $0 }, input: { _ in 1 }, message: { $0 }, consume: { _ in true })
            }
        }
    }
    let journal = DeliveryJournal(events: log.events)
    try journal.validateReferences()
    let arguments = journal.events.compactMap { event -> DeliveryReference<DecisionPoint.Argument>? in
        if case .offer(let ref, _) = event { return ref }
        return nil
    }
    #expect(Set(arguments.map(\.callID)).count == keys.count)
    #expect(Set(arguments.map(\.operationID)).count == 1)
    #expect(journal.events.count == 5 * keys.count)
}

@Test
private func deliveryJournalRejectsForgedRuntimeIdentitiesAndPreservesGaps() throws {
    let log = Mailbox()
    let producer = log.recording()
    let message = producer.message(dispatch: UUID(), address: UUID(), generation: 1)
    producer.send(decide: { 1 }, bind: { _ in message }, decision: { $0 },
                  input: { _ in 1 }, message: { $0 }, consume: { _ in false })
    let events = log.events
    try #require(events.count == 5)
    guard case .sample(_, let sample) = events[4],
          case .output(let output, let argument) = sample.point.link else {
        Issue.record("Missing real return sample")
        return
    }

    // The argument event was lost. The retained output can still name it.
    let orphan = DeliveryJournal(events: [events[4]])
    let data = try JSONEncoder().encode(orphan)
    let decoder = JSONDecoder()
    #expect(try decoder.decode(DeliveryJournal.self, from: data) == orphan)
    let wire = String(decoding: data, as: UTF8.self)
    let collision = wire.replacingOccurrences(of: output.eventID.uuidString, with: argument.eventID.uuidString)
    let damaged = Data(collision.utf8)
    let objectWithAlias = try #require(JSONSerialization.jsonObject(with: damaged) as? [String: Any])
    let payload = try JSONSerialization.data(withJSONObject: try #require(objectWithAlias["events"]))
    let badEvents = try decoder.decode([DeliveryEvent].self, from: payload)
    let forged = DeliveryJournal(events: badEvents)
    #expect(throws: (any Error).self) { try forged.validateReferences() }
    #expect(throws: (any Error).self) { try decoder.decode(DeliveryJournal.self, from: damaged) }
    var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    object["schema"] = 2
    let unknown = try JSONSerialization.data(withJSONObject: object)
    #expect(throws: DecodingError.self) { try decoder.decode(DeliveryJournal.self, from: unknown) }
}

private enum InterruptedSend: Error, CaseIterable { case bind, consume }

@Test(arguments: InterruptedSend.allCases)
private func throwingDeliveryStopsAtTheActualBoundary(_ failure: InterruptedSend) {
    for enabled in [false, true] {
        let log = Mailbox()
        let recording = enabled ? log.recording() : .disabled
        var bindings = 0, sends = 0, projections = 0
        func project() -> UInt32 { projections += 1; return 1 }
        #expect(throws: failure) {
            try recording.send(decide: { 1 }, bind: { _ in
                bindings += 1
                if failure == .bind { throw failure }
                return recording.message(dispatch: UUID(), address: UUID(), generation: 1)
            }, decision: { _ in project() }, input: { _ in project() }, message: { $0 }, consume: { _ in
                sends += 1
                throw failure
            })
        }
        #expect(bindings == 1)
        #expect(sends == (failure == .bind ? 0 : 1))
        #expect(projections == (enabled ? 1 + sends : 0))
        #expect(log.events.count == (enabled ? 2 + 2 * sends : 0))
        #expect(log.dropped.isEmpty)
    }
}
