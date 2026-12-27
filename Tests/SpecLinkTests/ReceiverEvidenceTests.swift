import Foundation
@testable import SpecEvidence
import SpecLink
import Testing

/// Capture real runtime references even for the adversarial journal edits.
private final class Capture: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [DecisionSample] = []

    func send(_ message: DeliveryEnvelope, job: UUID, decision: UInt32, input: UInt32,
              accepted: Bool) throws -> [DeliveryEvent] {
        let recorder = DecisionRecording<UInt32, UInt32, Bool>(
            operationID: message.operation, decision: { $0 }, input: { $0 },
            output: { $0 ? 1 : 0 }, offer: { [self] sample in
                lock.withLock { samples.append(sample) }
                return true
            }, dropped: { _ in })
        var observations: [DeliveryEvent] = []
        _ = try DecisionFlow.observe(recorder, decide: { decision }, bind: { _ in
            let choice = try #require(lock.withLock { samples.first })
            guard case .decision(let ref) = choice.point.link else { throw Missing.point }
            observations.append(.caller(run: message.run, job: job, choice: ref))
            return input
        }, consume: { _ in
            let sample = try #require(lock.withLock { samples.last })
            guard case .input(let argument, _) = sample.point.link else { throw Missing.point }
            observations.append(.offer(argument: argument, message: message))
            return accepted
        })
        return observations + lock.withLock { samples.map { .sample(run: message.run, $0) } }
    }

    private enum Missing: Error { case point }
}

private struct Episode {
    let run = UUID(), operation = UUID(), job = UUID(), dispatch = UUID(), receiver = UUID()
    var message: DeliveryEnvelope {
        .init(run: run, operation: operation, dispatch: dispatch, address: receiver, generation: 16)
    }
    let readID = UUID(), invocationID = UUID()
    var read: DeliveryID { .init(run: run, operation: operation, id: readID) }
    var invocation: DeliveryID { .init(run: run, operation: operation, id: invocationID) }

    func sent(decision: UInt32 = 1, code: UInt32 = 1, accepted: Bool = true) throws -> [DeliveryEvent] {
        try Capture().send(message, job: job, decision: decision, input: code, accepted: accepted)
    }

    var received: DeliveryEvent { .read(message, id: read, code: 1) }
    var entered: DeliveryEvent { .entry(read: read, invocation: invocation, receiver: receiver, code: 1) }
    var refusal: DeliveryEvent { .refusal(invocation: invocation) }
    var write: DeliveryEvent { .write(invocation: invocation) }

    func plan(_ policy: DeliveryPolicy = .oneWrite) throws -> DeliveryPlan {
        let target = DeliveryJob(id: job, dispatch: dispatch, receiver: receiver, generation: 16, policy: policy)
        return try ReceiverFixture.plan([target], run: run, operation: operation)
    }
}

@Test
private func deliveryPilotNeedsTheActualStopWitness() throws {
    let trial = Episode()
    let plan = try trial.plan()
    let sent = try trial.sent()
    let declined = try trial.sent(accepted: false)
    let cases: [([DeliveryEvent], DeliveryStop, DeliveryFinding.Boundary)] = [
        (declined, .declined, .output),
        (sent + [.discard(trial.message)], .discarded, .read),
        (sent + [trial.received, .filter(read: trial.read)], .filtered, .entry),
        (sent + [trial.received, trial.entered, trial.refusal], .refused, .effect)
    ]
    for (events, end, boundary) in cases {
        let fallback = DeliveryID(run: trial.run, operation: trial.operation, id: UUID())
        let report = plan.review(events: events + [.write(invocation: fallback)])
        #expect(report.unlinked == 1)
        #expect(report.status == .inconsistent)
        #expect(report.jobs[0].endpoint == .observed(end))
        #expect(report.jobs[0].witnesses == [end])
        #expect(report.jobs[0].applications == 0)
        #expect(report.jobs[0].findings == [.init(boundary: boundary, reason: .prohibited)])
        let missing = plan.review(events: Array(events.dropLast()))
        #expect(missing.status == .missingEvidence)
        #expect(missing.jobs[0].endpoint == .unknown)
        #expect(missing.jobs[0].witnesses.isEmpty)
        #expect(missing.jobs[0].findings.contains(.init(boundary: boundary, reason: .missing)))
    }
}

@Test
private func deliveryPilotRefusalDependsOnThePinnedPolicyAndAge() throws {
    let trial = Episode()
    let events = try trial.sent() + [trial.received, trial.entered]
    for policy in [DeliveryPolicy.oneWrite, .allowOldRefusal(current: 16), .allowOldRefusal(current: 17)] {
        let plan = try trial.plan(policy)
        let absent = plan.review(events: events)
        #expect(absent.status == .missingEvidence)
        #expect(absent.jobs[0].lastLinked == .entry)
        let stopped = plan.review(events: events + [trial.refusal])
        #expect(stopped.jobs[0].applications == 0)
        #expect(stopped.jobs[0].witnesses == [.refused])
        #expect(stopped.status == (policy == .allowOldRefusal(current: 17) ? .consistent : .inconsistent))
    }
}

@Test
private func deliveryPilotKeepsExclusiveOutcomesAndUnlinkedCalls() throws {
    let trial = Episode()
    let plan = try trial.plan(.allowOldRefusal(current: 17))
    let events = try trial.sent() + [trial.received, trial.entered, trial.write]
    let discard = plan.review(events: events + [.discard(trial.message)])
    #expect(discard.jobs[0].endpoint == .conflicting)
    #expect(discard.jobs[0].witnesses == [.discarded, .written])
    #expect(discard.jobs[0].findings.contains(.init(boundary: .read, reason: .conflict)))
    let both = plan.review(events: events + [trial.refusal])
    #expect(both.jobs[0].endpoint == .conflicting)
    #expect(both.jobs[0].witnesses == [.written, .refused])
    #expect(both.jobs[0].findings == [.init(boundary: .effect, reason: .conflict)])
    #expect(both.status == .inconsistent)

    let other = DeliveryID(run: trial.run, operation: trial.operation, id: UUID())
    let refusal = DeliveryEvent.refusal(invocation: other)
    let direct = plan.review(events: events + [refusal])
    #expect(direct.jobs[0].witnesses == [.written])
    #expect(direct.unlinked == 1)
    let second = DeliveryEvent.entry(read: trial.read, invocation: other, receiver: trial.receiver, code: 1)
    let two = plan.review(events: events + [second, refusal])
    #expect(two.jobs[0].findings.contains(.init(boundary: .entry, reason: .duplicate)))
}

@Test
private func deliveryPilotRetainsSubstitutionAndLossWithoutRepair() throws {
    let trial = Episode()
    let plan = try trial.plan()
    let censored = try trial.sent(decision: 2).filter {
        if case .sample(_, let sample) = $0, case .output = sample.point.link { return false }
        return true
    }
    let events = censored + [trial.received, trial.entered, trial.write]
    let result = plan.review(events: events)
    #expect(result.status == .inconsistent)
    #expect(result.jobs[0].findings == [
        .init(boundary: .argument, reason: .mismatch(expected: 2, observed: 1)),
        .init(boundary: .output, reason: .missing)
    ])
    #expect(result.jobs[0].applications == 1)
    let outside = try trial.sent(decision: 989_878)
    let redacted = plan.review(events: outside + [trial.received, trial.entered, trial.write])
    #expect(redacted.jobs[0].findings == [.init(boundary: .decision, reason: .invalidProjection)])
    #expect(!String(reflecting: redacted).contains("989878"))
    let gap = try trial.sent().filter {
        if case .sample(_, let sample) = $0, case .input = sample.point.link { return false }
        return true
    }
    let unknown = plan.review(events: gap + [trial.received, trial.entered, trial.write])
    #expect(unknown.status == .missingEvidence)
    #expect(unknown.jobs[0].lastLinked == .decision)
    #expect(unknown.jobs[0].applications == 0)
    #expect(unknown.unlinked > 0)
}

@Test
private func deliveryPilotRejectsAmbiguousDispatches() throws {
    let trial = Episode()
    let plan = try trial.plan()
    let sent = try trial.sent()
    let events = sent + [trial.received, trial.entered, trial.write]
    let changed = DeliveryEnvelope(run: trial.run, operation: trial.operation, dispatch: trial.dispatch,
                                  address: UUID(), generation: 18)
    let other = try Capture().send(changed, job: UUID(), decision: 1, input: 1, accepted: true)
    let collision = plan.review(events: events + other)
    #expect(collision.jobs[0].applications == 0)
    #expect(collision.jobs[0].findings.contains(.init(boundary: .dispatch, reason: .conflict)))
    let substitution = plan.review(events: sent + [.read(changed, id: trial.read, code: 1), trial.entered, trial.write])
    #expect(substitution.jobs[0].findings.contains(.init(boundary: .read, reason: .binding)))
    #expect(substitution.status == .inconsistent)
    #expect(substitution.jobs[0].applications == 0)

    let second = DeliveryID(run: trial.run, operation: trial.operation, id: UUID())
    let conflictingReads = events + [
        .read(trial.message, id: second, code: 2),
        .entry(read: second, invocation: .init(run: trial.run, operation: trial.operation, id: UUID()),
               receiver: UUID(), code: 1)
    ]
    let forward = plan.review(events: conflictingReads)
    #expect(forward.status == .inconsistent)
    #expect(forward == plan.review(events: Array(conflictingReads.reversed())))
}

@Test
private func deliveryPilotRejectsForeignReferences() throws {
    let trial = Episode()
    let plan = try trial.plan()
    let sent = try trial.sent()
    let foreignRun = UUID()
    let copied = sent.map { event -> DeliveryEvent in
        if case .sample(_, let sample) = event, case .decision = sample.point.link {
            return .sample(run: foreignRun, sample)
        }
        return event
    }
    let changed = plan.review(events: copied + [trial.received, trial.entered, trial.write])
    #expect(changed.jobs[0].findings == [
        .init(boundary: .decision, reason: .missing), .init(boundary: .decision, reason: .brokenLink)
    ])
    #expect(changed.status == .inconsistent)
    #expect(changed.jobs[0].lastLinked == .caller)
    let movedCaller = sent.map { event -> DeliveryEvent in
        if case .caller(_, let job, let choice) = event {
            return .caller(run: foreignRun, job: job, choice: choice)
        }
        return event
    }
    let misplaced = plan.review(events: movedCaller + [trial.received, trial.entered, trial.write])
    #expect(misplaced.status == .inconsistent)
    #expect(misplaced.jobs[0].applications == 0)
    let localEvents = sent + [trial.received, trial.entered, trial.write]
    for (run, operation) in [(foreignRun, trial.operation), (trial.run, UUID())] {
        let foreign = DeliveryEnvelope(run: run, operation: operation, dispatch: trial.dispatch,
                                      address: trial.receiver, generation: 16)
        let otherRead = DeliveryID(run: run, operation: operation, id: trial.readID)
        let otherCall = DeliveryID(run: run, operation: operation, id: trial.invocationID)
        let another = try Capture().send(foreign, job: trial.job, decision: 1, input: 1, accepted: true) + [
            .read(foreign, id: otherRead, code: 1),
            .entry(read: otherRead, invocation: otherCall, receiver: trial.receiver, code: 1),
            .refusal(invocation: otherCall)
        ]
        let mixed = plan.review(events: localEvents + another)
        #expect(mixed.jobs == plan.review(events: localEvents).jobs)
        #expect(mixed.unlinked == another.count)
        let absent = Array(localEvents.dropLast())
        let mixedGap = plan.review(events: absent + another)
        #expect(mixedGap.jobs == plan.review(events: absent).jobs)
        #expect(mixedGap.status == .missingEvidence)
    }
    let separate = try trial.sent()
    let switched = sent.filter { if case .offer = $0 { false } else { true } }
        + separate.filter { if case .offer = $0 { true } else { false } }
    let wrongCall = plan.review(events: switched + [trial.received, trial.entered, trial.write])
    #expect(wrongCall.status == .inconsistent)
    #expect(wrongCall.jobs[0].lastLinked == .argument)
    #expect(wrongCall.jobs[0].applications == 0)
    for foreign in [DeliveryID(run: UUID(), operation: trial.operation, id: trial.invocationID),
                    DeliveryID(run: trial.run, operation: UUID(), id: trial.invocationID)] {
        let wrongOperation = plan.review(events: sent + [trial.received, trial.entered, .write(invocation: foreign)])
        #expect(wrongOperation.jobs[0].applications == 0)
        #expect(wrongOperation.jobs[0].lastLinked == .entry)
        #expect(wrongOperation.status == .inconsistent)
        let replaced = DeliveryEvent.entry(read: trial.read, invocation: foreign, receiver: trial.receiver, code: 1)
        let wrongInvocation = plan.review(events: sent + [trial.received, replaced, trial.write])
        #expect(wrongInvocation.jobs[0].applications == 0)
        #expect(wrongInvocation.status == .inconsistent)
    }
}

@Test
private func deliveryPilotReportsOnlyLinkedApprovedFacts() throws {
    let trial = Episode()
    let plan = try trial.plan()
    for code: UInt32 in [1, 2] {
        let events = try trial.sent(decision: code, code: code) + [
            .read(trial.message, id: trial.read, code: code),
            .entry(read: trial.read, invocation: trial.invocation, receiver: trial.receiver, code: code),
            trial.write
        ]
        let report = plan.review(events: events)
        #expect(report.status == .consistent)
        let facts = report.jobs[0].trace
        #expect(facts.decision == .observed(code))
        #expect(facts.argument == .observed(code))
        #expect(facts.dispatch == .observed(trial.dispatch))
        #expect(facts.address == .observed(trial.receiver))
        #expect(facts.accepted == .observed(true))
        #expect(facts.reads == [.init(id: trial.readID, code: .observed(code))])
        #expect(facts.entries == [.init(read: trial.readID, invocation: trial.invocationID,
                                       receiver: .observed(trial.receiver), code: .observed(code),
                                       effects: [.written])])
    }

    let second = DeliveryJob(id: UUID(), dispatch: UUID(), receiver: UUID(), generation: 16, policy: .oneWrite)
    let assigned = DeliveryJob(id: trial.job, dispatch: trial.dispatch, receiver: trial.receiver,
                               generation: 16, policy: .oneWrite)
    let pair = try ReceiverFixture.plan([assigned, second], run: trial.run, operation: trial.operation)
    let swapped = try trial.sent() + [
        trial.received,
        .entry(read: trial.read, invocation: trial.invocation, receiver: second.receiver, code: 1), trial.write
    ]
    let crossed = pair.review(events: swapped)
    let actual = try #require(crossed.jobs[0].trace.entries.first)
    #expect(actual.receiver == .observed(second.receiver))
    #expect(actual.effects == [.written])
    #expect(crossed.jobs[0].status == .inconsistent)

    let unknown = UUID()
    let edited = try trial.sent() + [
        trial.received,
        .entry(read: trial.read, invocation: trial.invocation, receiver: unknown, code: 934_821), trial.write
    ]
    let redacted = plan.review(events: edited)
    let entry = try #require(redacted.jobs[0].trace.entries.first)
    #expect(entry.receiver == .withheld)
    #expect(entry.code == .withheld)
    #expect(!String(reflecting: redacted).contains("934821"))
    #expect(!String(reflecting: redacted).contains(unknown.uuidString))
    #expect(plan.review(events: []).jobs[0].trace == DeliveryTrace())
}


@Test
private func deliveryPilotDoesNotAttributeThroughAmbiguousIDs() throws {
    let trial = Episode()
    let plan = try trial.plan()
    let events = try trial.sent() + [trial.received, trial.entered, trial.write]
    let entry = DeliveryEvent.entry(read: trial.read, invocation: trial.invocation, receiver: UUID(), code: 2)
    let ambiguous = events + [entry]
    let conflicting = plan.review(events: ambiguous)
    #expect(conflicting == plan.review(events: Array(ambiguous.reversed())))
    #expect(conflicting.jobs[0].findings.contains(.init(boundary: .entry, reason: .conflict)))
    #expect(conflicting.jobs[0].applications == 0)
    #expect(conflicting.jobs[0].trace.entries.count == 2)
    #expect(conflicting.jobs[0].trace.entries.allSatisfy { $0.effects.isEmpty })
    #expect(conflicting.unlinked == 1)
    #expect(conflicting.jobs[0].endpoint == .conflicting)

    let readings = events + [.read(trial.message, id: trial.read, code: 2)]
    let disputed = plan.review(events: readings)
    #expect(disputed == plan.review(events: Array(readings.reversed())))
    #expect(disputed.jobs[0].findings.contains(.init(boundary: .read, reason: .conflict)))
    #expect(disputed.jobs[0].findings.allSatisfy { $0.boundary == .read })
    #expect(disputed.jobs[0].lastLinked == .dispatch)
    #expect(disputed.jobs[0].trace.reads.count == 2)
    #expect(disputed.jobs[0].trace.entries.isEmpty)
    #expect(disputed.jobs[0].applications == 0)
    #expect(disputed.unlinked == 2)
    #expect(plan.review(events: events + events) == plan.review(events: events))
}
