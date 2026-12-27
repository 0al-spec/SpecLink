import Foundation
@testable import SpecEvidence
import SpecLink
import Testing

private enum Outcome: UInt32 { case failed = 1, completed = 2 }
private enum Fault { case none, swapKeys, swapPanels, twice, beforeSend, afterRead }
private enum Mode { case on, loseReturn, off }

private struct Letter: Equatable, Sendable {
    let dispatch, address: UUID
    let generation: Int
    let value: Outcome
}

// A fresh recorder for one call. Its input reference stays local to this
// invocation even when two identical decisions are active in the operation.
private final class Call: @unchecked Sendable {
    private let lock = NSLock()
    private var argument: DecisionReference<DecisionPoint.Argument>?
    private var events: [DeliveryEvent] = []
    private var projections = 0

    private func project(_ code: UInt32) -> UInt32 {
        lock.withLock { projections += 1 }
        return code
    }

    func recording(_ job: DeliveryJob, run: UUID, operation: UUID, mode: Mode)
        -> DecisionRecording<Outcome, Letter, Bool> {
        return .init(operationID: operation, decision: { self.project($0.rawValue) },
                     input: { self.project($0.value.rawValue) }, output: { self.project($0 ? 1 : 0) },
                     offer: { [self] sample in
            lock.withLock {
                switch sample.point.link {
                case .decision(let choice):
                    events.append(.caller(run: run, job: job.id, choice: choice))
                case .input(let input, _):
                    argument = input
                case .output where mode == .loseReturn:
                    return false
                default: break
                }
                events.append(.sample(run: run, sample))
                return true
            }
        }, dropped: { _ in })
    }

    func sending(_ message: DeliveryEnvelope) {
        lock.withLock {
            if let argument { events.append(.offer(argument: argument, message: message)) }
        }
    }

    var snapshot: ([DeliveryEvent], Int) { lock.withLock { (events, projections) } }
}

private struct Panel: Equatable, Sendable {
    let id: UUID
    var warnings = 1
    var writes: [Letter] = []
    var incomplete: Bool { warnings > 0 }

    mutating func apply(_ letter: Letter, read: DeliveryID, journal: inout [DeliveryEvent]?) {
        let invocation = DeliveryID(run: read.run, operation: read.operation, id: UUID())
        journal?.append(.entry(read: read, invocation: invocation, receiver: id, code: letter.value.rawValue))
        guard letter.generation == 17 else {
            journal?.append(.refusal(invocation: invocation))
            return
        }
        if letter.value == .failed { warnings += 1 }
        writes.append(letter)
        journal?.append(.write(invocation: invocation))
    }
}

private struct Trial: Sendable {
    let jobs = (0..<2).map { _ in
        DeliveryJob(id: UUID(), dispatch: UUID(), receiver: UUID(), generation: 17, policy: .oneWrite)
    }

    struct Result {
        let plan: DeliveryPlan
        let events: [DeliveryEvent]
        let projections: Int
        let sends: [Letter]
        let returns: [Bool]
        let panels: [Panel]
    }

    func run(_ fault: Fault = .none, mode: Mode = .on) async throws -> Result {
        let run = UUID(), operation = UUID()
        let plan = try ReceiverFixture.plan(jobs, run: run, operation: operation)
        @Sendable func message(_ letter: Letter) -> DeliveryEnvelope {
            .init(run: run, operation: operation, dispatch: letter.dispatch,
                  address: letter.address, generation: letter.generation)
        }
        let (stream, queue) = AsyncStream.makeStream(of: Letter.self, bufferingPolicy: .bufferingOldest(2))
        var sends = [Letter](), returns = [Bool](), events = [DeliveryEvent]()
        var projections = 0
        for (index, job) in jobs.enumerated() {
            let call = Call()
            let recording = call.recording(job, run: run, operation: operation,
                                           mode: index == 0 ? mode : .on)
            let accepted = DecisionFlow.observe(mode == .off ? nil : recording, decide: { .failed }, bind: { choice in
                Letter(dispatch: fault == .swapKeys ? jobs[1 - index].dispatch : job.dispatch,
                       address: job.receiver, generation: job.generation,
                       value: fault == .beforeSend ? .completed : choice)
            }, consume: { letter in
                sends.append(letter)
                if mode != .off { call.sending(message(letter)) }
                if case .enqueued = queue.yield(letter) { return true }
                return false
            })
            returns.append(accepted)
            let (samples, count) = call.snapshot
            events += samples
            projections += count
        }
        queue.finish()
        let consumer = Task.detached {
            var journal: [DeliveryEvent]? = mode == .off ? nil : []
            var panels = self.jobs.map { Panel(id: $0.receiver) }
            var work: [(Letter, DeliveryID)] = []
            for await letter in stream {
                let read = DeliveryID(run: run, operation: operation, id: UUID())
                journal?.append(.read(message(letter), id: read, code: letter.value.rawValue))
                guard letter.generation == 17 else {
                    journal?.append(.filter(read: read))
                    continue
                }
                work.append((letter, read))
            }
            if fault == .twice, let first = work.first { work = [first, first] }
            for (letter, read) in work.reversed() {
                let target = panels[0].id == letter.address ? 0 : 1
                let input = fault == .afterRead
                    ? Letter(dispatch: letter.dispatch, address: letter.address,
                             generation: letter.generation, value: .completed) : letter
                panels[fault == .swapPanels ? 1 - target : target].apply(input, read: read, journal: &journal)
            }
            return (panels, journal ?? [])
        }
        let (panels, observations) = await consumer.value
        return Result(plan: plan, events: events + observations, projections: projections,
                      sends: sends, returns: returns, panels: panels)
    }
}

@Test
private func twoAcceptedOffersLeaveThePanelObligationOpen() async throws {
    let result = try await Trial().run()
    #expect(result.returns == [true, true])
    let sender = result.events.filter {
        switch $0 {
        case .caller, .sample, .offer: true
        default: false
        }
    }
    let report = result.plan.review(events: sender)
    #expect(report.status == .missingEvidence)
    for job in report.jobs {
        #expect(job.applications == 0)
        #expect(job.findings.contains(.init(boundary: .read, reason: .missing)))
    }
}

@Test
private func reverseApplicationsKeepTheirCallsAcrossJournalPermutation() async throws {
    let trial = Trial()
    let result = try await trial.run()
    #expect(result.returns == [true, true])
    #expect(result.panels.map(\.writes) == result.sends.map { [$0] })
    let order = result.events.compactMap { event -> UUID? in
        if case let .entry(_, _, receiver, _) = event { return receiver }
        return nil
    }
    #expect(order == trial.jobs.reversed().map(\.receiver))
    let report = result.plan.review(events: result.events)
    #expect(report.status == .consistent)
    #expect(report.jobs.map(\.job) == trial.jobs.map(\.id))
    #expect(report.jobs.map(\.applications) == [1, 1])
    #expect(report.mode == "provider_reported")
    #expect(report.admission == "not_evaluated")
    #expect(result.plan.review(events: Array(result.events.reversed())) == report)

    let anonymous = result.events.filter { if case .caller = $0 { false } else { true } }
    let unresolved = result.plan.review(events: anonymous)
    #expect(unresolved.status == .missingEvidence)
    #expect(unresolved.jobs.allSatisfy { $0.findings.contains(.init(boundary: .caller, reason: .missing)) })
}

@Test(arguments: [Fault.swapKeys, .swapPanels])
private func distinguishCrossedOffersFromCrossedReceivers(_ fault: Fault) async throws {
    let result = try await Trial().run(fault)
    #expect(result.returns == [true, true])
    let report = result.plan.review(events: result.events)
    let expected = fault == .swapKeys ? DeliveryFinding(boundary: .dispatch, reason: .binding)
                                      : DeliveryFinding(boundary: .entry, reason: .receiver)
    for job in report.jobs {
        #expect(job.status == .inconsistent)
        #expect(job.findings.first == expected)
        #expect(job.witnesses == [.written])
    }
}

@Test
private func countInvocationsEvenWhenBothReadsSucceeded() async throws {
    let trial = Trial()
    let twice = try await trial.run(.twice)
    #expect(twice.panels.map(\.writes.count) == [2, 0])
    let report = twice.plan.review(events: twice.events)
    #expect(report.jobs.map(\.applications) == [2, 0])
    #expect(report.jobs[0].findings.contains { $0.reason == .duplicate })
    #expect(report.jobs[1].status == .missingEvidence)

    let once = try await trial.run()
    let write = try #require(once.events.first { if case .write = $0 { true } else { false } })
    let replay = once.plan.review(events: once.events + [write])
    #expect(replay.jobs.map(\.applications) == [1, 1])
    let gap = once.plan.review(events: once.events.filter { $0 != write })
    #expect(gap.status == .missingEvidence)
    #expect(gap.jobs.map(\.applications) == [1, 0])
    #expect(gap.jobs[1].findings.contains(.init(boundary: .effect, reason: .missing)))
}

@Test(arguments: [Fault.beforeSend, .afterRead])
private func locateSubstitutionDespiteIdenticalPhase(_ fault: Fault) async throws {
    let trial = Trial()
    let faithful = try await trial.run()
    let changed = try await trial.run(fault)
    #expect(faithful.panels.map(\.warnings) == [2, 2])
    #expect(changed.panels.map(\.warnings) == [1, 1])
    #expect(faithful.panels.allSatisfy { $0.incomplete })
    #expect(changed.panels.allSatisfy { $0.incomplete })
    #expect(changed.returns == [true, true])
    let report = changed.plan.review(events: changed.events)
    let mismatch = DeliveryFinding(boundary: fault == .beforeSend ? .argument : .entry,
                                   reason: .mismatch(expected: 1, observed: 2))
    for job in report.jobs {
        #expect(job.status == .inconsistent)
        #expect(job.findings.first == mismatch)
        #expect(job.applications == 1)
    }
}

@Test
private func recorderLossAndOptOutPreserveQueueBehavior() async throws {
    let trial = Trial()
    let on = try await trial.run()
    let loss = try await trial.run(mode: .loseReturn)
    let off = try await trial.run(mode: .off)
    #expect(on.projections == 6)
    #expect(loss.projections == 6)
    #expect(off.projections == 0)
    #expect(off.events.isEmpty)
    for result in [loss, off] {
        #expect(result.sends == on.sends)
        #expect(result.returns == on.returns)
        #expect(result.panels == on.panels)
    }
    let report = loss.plan.review(events: loss.events)
    #expect(report.jobs.map(\.status) == [.missingEvidence, .consistent])
    #expect(report.jobs[0].findings == [.init(boundary: .output, reason: .missing)])
    #expect(report.jobs.map(\.applications) == [1, 1])
}
