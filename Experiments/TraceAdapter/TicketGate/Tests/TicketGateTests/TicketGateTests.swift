import Foundation
import SpecificationTrace
import SpecLinkTrace
import TicketGate
import Testing

private extension Handoff {
    func plain(_ site: UInt64 = 11) -> AssociationStatus {
        review(at: site, under: pins, stage: PlainResolution.self, policy: { _, rule in rule == nil })
    }
}

private func invoke(_ run: GateRun, _ choice: Access = .deny, at site: UInt64 = 11,
                    bind: (Access) -> Command = Command.init,
                    consume: (Command) -> Gate = controller) -> Gate {
    run.operation.producer(at: 1).choose({ choice }, project: { $0.rawValue })
        .deliver(to: run.use(site), through: binding, bind: bind, consume: consume,
                 onAbstention: { Issue.record("Unexpected abstention"); return .open })
}

@Test func maskingAndIndependentOracle() {
    let cases: [(Access, (Access) -> Command, (Command) -> Gate, Gate, Finding)] = [
        (.deny, { _ in Command(.allow) }, stuck, .closed, .wrongInput),
        (.allow, Command.init, controller, .open, .wrongDecision),
        (.allow, Command.init, stuck, .closed, .wrongReturn)
    ]
    for (access, bind, consume, result, finding) in cases {
        let run = GateRun()
        #expect(invoke(run, access, bind: bind, consume: consume) == result)
        let evidence = run.operation.close()
        #expect(evidence.plain() == .linked)
        let expected: Access = finding == .wrongDecision ? .deny : access
        #expect(run.journal.check(at: 11, operation: evidence.pins.operation, expected: expected) == finding)
        if finding == .wrongDecision {
            #expect(run.journal.check(at: 11, operation: evidence.pins.operation, expected: .allow) == .agreed)
        }
    }
}

@Test func independentLoss() {
    let trial = GateRun(journal: GateJournal(loseArgument: true))
    #expect(invoke(trial) == .closed)
    let view = trial.operation.close()
    #expect(view.plain() == .linked)
    #expect(view.links[11]?.samples.count == 3)
    #expect(trial.journal.samples(at: 11).count == 2)
    #expect(trial.journal.drops == 1)
    #expect(trial.journal.check(at: 11, operation: view.pins.operation, expected: .deny) == .missingInput)
}

@Test func diagnostics() throws {
    for session in [TraceSession(), TraceSession.disabled(), TraceSession(capacity: 0)] {
        let trial = GateRun(tracing: session)
        var projections = 0
        var effects: [String] = []
        let selected = trial.operation.producer(at: 1).choose({
            effects.append("decide")
            return Access.deny
        }, project: { value in
            projections += 1
            return value.rawValue
        })
        let gate = selected.deliver(to: trial.use(11), through: binding, bind: {
            effects.append("bind")
            return Command($0)
        }, consume: {
            effects.append("consume")
            return ignoresDecision($0)
        }, onAbstention: { .closed })
        let view = trial.operation.close()
        #expect(effects == ["decide", "bind", "consume"])
        #expect(gate == .open)
        #expect(trial.journal.check(at: 11, operation: view.pins.operation, expected: .deny) == .wrongReturn)
        #expect(trial.journal.drops == 0)
        if !view.trace.isEnabled {
            #expect(projections == 0)
            #expect(view.plain() == .off)
            #expect(view.trace.records.isEmpty)
        } else if view.trace.lossCount > 0 {
            #expect(view.plain() == .missingOrigin)
            #expect(view.trace.records.isEmpty)
        } else {
            #expect(projections == 1)
            #expect(view.plain() == .linked)
        }
    }
}

@Test func replayAndScope() throws {
    let trial = GateRun([11: 1, 12: 1])
    let selected = trial.operation.producer(at: 1).choose({ Access.deny }, project: { $0.rawValue })
    for site: UInt64 in [11, 12] {
        _ = selected.deliver(to: trial.use(site), through: binding, bind: Command.init,
                             consume: controller, onAbstention: { .open })
    }
    let view = trial.operation.close()
    let one = try #require(view.links[11])
    let two = try #require(view.links[12])
    #expect(one.origin == two.origin)
    #expect(view.plain(11) == .linked)
    #expect(view.plain(12) == .linked)
    let pins = view.pins
    let wrongPlan = TracePins(run: pins.run, build: pins.build, passport: pins.passport,
                              plan: UUID(), operation: pins.operation)
    #expect(view.review(at: 11, under: wrongPlan, stage: PlainResolution.self,
                        policy: { _, _ in true }) == .invalidOrigin)
    #expect(view.review(at: 11, under: view.pins, stage: SelectedStage.self,
                        policy: { _, _ in true }) == .invalidOrigin)
    let foreign = GateRun()
    _ = selected.deliver(to: foreign.use(11), through: binding, bind: Command.init,
                         consume: controller, onAbstention: { .open })
    #expect(foreign.operation.close().plain() == .invalidOrigin)
    let repeated = GateRun()
    let local = repeated.operation.producer(at: 1).choose({ Access.deny }, project: { $0.rawValue })
    for _ in 1...2 {
        _ = local.deliver(to: repeated.use(11), through: binding, bind: Command.init,
                          consume: controller, onAbstention: { .open })
    }
    #expect(repeated.operation.close().plain() == .replay)
}

@Test func freeze() async {
    let trial = GateRun([11: 1, 12: 1])
    let selected = trial.operation.producer(at: 1).choose({ Access.deny }, project: { $0.rawValue })
    _ = selected.deliver(to: trial.use(11), through: binding, bind: Command.init,
                         consume: controller, onAbstention: { .open })
    let frozen = trial.operation.close()
    let result = await Task.detached {
        selected.deliver(to: trial.use(12), through: binding, bind: Command.init,
                         consume: controller, onAbstention: { .open })
    }.value
    #expect(result == .closed)
    #expect(trial.journal.samples(at: 12).count == 3)
    #expect(frozen.pending == [12])
    #expect(trial.operation.close().pending == [12])
    #expect(trial.operation.session.snapshot() == frozen.trace)
    #expect(trial.operation.producer(at: 1).invocation.point(PlainResolution.self) == .lost(.closed))
}

@Test func failures() throws {
    struct Failure: Error, Equatable { let detail: String }
    for session in [TraceSession(), .disabled(), TraceSession(capacity: 0)] {
        let run = GateRun(tracing: session)
        let producer = run.operation.producer(at: 1)
        let failure = Failure(detail: "private-failure")
        #expect(throws: failure) {
            _ = try producer.choose({ () throws -> Access in throw failure }, project: { $0.rawValue })
        }
        #expect(run.operation.session.snapshot().records.isEmpty)
        let selected = producer.choose({ Access.deny }, project: { $0.rawValue })
        #expect(throws: CancellationError.self) {
            try selected.deliver(to: run.use(11), through: binding, bind: Command.init,
                                 consume: { _ in throw CancellationError() }, onAbstention: { .open })
        }
        let view = run.operation.close()
        #expect(run.journal.samples(at: 11).count == 2)
        #expect(run.journal.check(at: 11, operation: view.pins.operation, expected: .deny) == .missingReturn)
        #expect(!view.trace.records.contains { $0.identity.is(ReturnStage.self) })
        if view.trace.lossCount == 0 && view.trace.isEnabled { #expect(view.plain() == .partial) }
    }
}

@Test func undeclaredSitesDoNotInterruptControl() {
    let run = GateRun()
    let foreign = run.operation.producer(at: 9).choose({ Access.deny }, project: { $0.rawValue })
    for site: UInt64 in [11, 99] {
        let gate = foreign.deliver(to: run.use(site), through: binding, bind: Command.init,
                                   consume: controller, onAbstention: { .open })
        #expect(gate == .closed)
        #expect(run.journal.samples(at: site).count == 3)
    }
    let view = run.operation.close()
    #expect(view.plain() == .invalidOrigin)
    #expect(view.plain(99) == .invalidOrigin)
}

@Test func mismatchedProjection() {
    let run = GateRun()
    let selected = run.operation.producer(at: 1).choose({ Access.deny }, project: { _ in Access.allow.rawValue })
    _ = selected.deliver(to: run.use(11), through: binding, bind: Command.init,
                         consume: controller, onAbstention: { .open })
    let view = run.operation.close()
    #expect(view.plain() == .changedDecision)
    #expect(run.journal.check(at: 11, operation: view.pins.operation, expected: .deny) == .agreed)
}
