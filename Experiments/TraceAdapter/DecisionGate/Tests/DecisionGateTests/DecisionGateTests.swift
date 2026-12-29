import Foundation
import SpecificationCore
import SpecificationTrace
import SpecLinkTrace
import SwiftDecision
import TicketGate
import Testing

extension DecisionResult: @retroactive Resolution {
    public typealias Stage = DecisionResolutionStage
    public var basis: RuleBasis { .required(governingRule.map(\.identity)) }

    public var selection: SelectionOutcome<Value> {
        switch outcome {
        case let .accepted(value), let .fallback(value, _): .selected(value)
        case .abstained: .abstained
        }
    }
}

private func resolve(_ producer: Producer, fallback: Access?, accepted: Bool) async throws -> DecisionResult<Access> {
    let backend = ClosureDecisionBackend { _ in
        DecisionPrediction(probabilities: accepted ? [0.99, 0.01] : [0.5, 0.5], modelIdentifier: "private-model")
    }
    let result = try await DecisionEngine(backend: backend).choice(
        instructions: "private-prompt", context: "private-context",
        options: [ChoiceOption(label: Access.deny, description: "Deny"),
                  ChoiceOption(label: Access.allow, description: "Allow")],
        fallback: fallback, tracing: producer.invocation
    )
    #expect(result.orderedTrace.records.count == result.trace.count + result.specificationTrace.count)
    if case let .fallback(_, reason) = result.outcome { #expect(reason.contains("confidence ")) }
    return result
}

private func decision(_ producer: Producer, fallback: Access?, accepted: Bool) async throws -> Selection<Access> {
    let result = try await resolve(producer, fallback: fallback, accepted: accepted)
    return producer.map(result, project: { $0.rawValue })
}

private func governs(_ resolution: TraceRecord, _ rule: TraceRecord?) -> Bool {
    guard let rule, resolution.after == rule.identity, rule.identity.is(SpecificationRuleStage.self), rule.kind == .completed,
          rule.site == DecisionResolutionStage.acceptancePolicySite else { return false }
    switch DecisionResolution(rawValue: resolution.category) {
    case .accepted: return rule.category == SpecificationRuleCategory.satisfied.rawValue
    case .fallback, .abstained: return rule.category == SpecificationRuleCategory.unsatisfied.rawValue
    case nil: return false
    }
}

@Test(arguments: [true, false])
func fanout(accepted: Bool) async throws {
    let trial = GateRun([11: 1, 12: 1])
    let operation = trial.operation
    let selected = try await decision(operation.producer(at: 1), fallback: .deny, accepted: accepted)
    await Task.yield()
    for (site, controller) in [(UInt64(11), controller), (12, ignoresDecision)] {
        let returned = selected.deliver(to: trial.use(site), through: binding, bind: Command.init,
                                        consume: controller, onAbstention: { Issue.record("No value"); return .closed })
        #expect(returned == (site == 11 ? .closed : .open))
    }
    let snapshot = operation.close()
    let first = try #require(snapshot.links[11])
    let second = try #require(snapshot.links[12])
    #expect(first.origin == second.origin)
    guard case let .recorded(id) = first.origin else { Issue.record("No origin"); return }
    let resolution = try #require(snapshot.record(id))
    let publicTrace = String(reflecting: snapshot.trace)
    for secret in ["private-prompt", "private-model", "private-context", "confidence ", "acceptance policy"] {
        #expect(!publicTrace.contains(secret))
    }
    #expect(resolution.category == (accepted ? DecisionResolution.accepted : .fallback).rawValue)
    guard case let .decision(one) = first.samples.first?.point.link,
          case let .decision(two) = second.samples.first?.point.link else {
        Issue.record("Missing native choices")
        return
    }
    #expect(one.callID != two.callID)
    #expect(one.eventID != two.eventID)
    guard case let .required(.recorded(used)) = first.basis else { Issue.record("Missing policy"); return }
    #expect(resolution.after == used)
    let governing = try #require(snapshot.record(used))
    let substitutes = snapshot.trace.records.filter {
        $0.identity != governing.identity && $0.identity.is(SpecificationRuleStage.self)
            && $0.category == governing.category
    }
    #expect(!substitutes.isEmpty)
    #expect(!governs(resolution, nil))
    for other in substitutes { #expect(!governs(resolution, other)) }
    for (site, reference) in [(UInt64(11), one), (12, two)] {
        #expect(snapshot.review(at: site, under: operation.pins, stage: DecisionResolutionStage.self,
                                policy: governs) == .linked)
        let finding = trial.journal.check(at: site, operation: operation.pins.operation, expected: .deny)
        #expect(finding == (site == 11 ? .agreed : .wrongReturn))
        #expect(snapshot.links[site]?.samples == trial.journal.samples(at: site))
        let codes = trial.journal.samples(at: site).map(\.code)
        #expect(codes == [1, 1, site == 11 ? 10 : 20])
        let line: [String: Any] = [
            "operation": reference.operationID.uuidString, "call": reference.callID.uuidString,
            "choice": reference.eventID.uuidString, "site": site, "codes": codes,
            "policy": governing.start.sequence, "resolution": resolution.category,
            "origin": resolution.start.sequence, "finding": finding.rawValue,
            "source": "provider_reported", "admission": "not_evaluated"
        ]
        let json = try JSONSerialization.data(withJSONObject: line, options: [.sortedKeys])
        let fields = try #require(JSONSerialization.jsonObject(with: json) as? [String: Any])
        let allowed: Set<String> = [
            "operation", "call", "choice", "site", "codes", "policy", "resolution",
            "origin", "finding", "source", "admission"
        ]
        #expect(Set(fields.keys) == allowed)
        let serialized = String(decoding: json, as: UTF8.self)
        #expect(!serialized.contains("private-"))
        #expect(!serialized.contains("confidence "))
        print(serialized)
    }
}

@Test func crossedRetries() async throws {
    let trial = GateRun([11: 1, 12: 2])
    let operation = trial.operation
    let accepted = try await decision(operation.producer(at: 1), fallback: .deny, accepted: true)
    let fallback = try await decision(operation.producer(at: 2), fallback: .deny, accepted: false)
    await Task.yield()
    for (site, selected) in [(UInt64(11), fallback), (12, accepted)] {
        let result = selected.deliver(to: trial.use(site), through: binding, bind: Command.init,
                                      consume: controller, onAbstention: { Issue.record("No value"); return .open })
        #expect(result == .closed)
    }
    let snapshot = operation.close()
    for site: UInt64 in [11, 12] {
        #expect(snapshot.review(at: site, under: operation.pins, stage: DecisionResolutionStage.self,
                                policy: governs) == .invalidOrigin)
        #expect(trial.journal.check(at: site, operation: operation.pins.operation, expected: .deny) == .agreed)
    }
}

@Test func abstention() async throws {
    let trial = GateRun()
    let operation = trial.operation
    let selection = try await decision(operation.producer(at: 1), fallback: nil, accepted: false)
    let gate = selection.deliver(to: trial.use(11), through: binding, bind: Command.init,
                                 consume: { _ in Issue.record("Controller was called"); return .open },
                                 onAbstention: { .closed })
    let snapshot = operation.close()
    #expect(gate == .closed)
    #expect(trial.journal.samples(at: 11).isEmpty)
    #expect(!snapshot.trace.records.contains { $0.identity.is(SelectedStage.self) })
    #expect(snapshot.review(at: 11, under: operation.pins, stage: DecisionResolutionStage.self,
                            policy: governs) == .abstained)
}

/// Tamper only with the predecessor observed at the checkpoint. The engine's
/// witness, label and real controller journal stay available for comparison.
private struct Redirected: Resolution {
    let origin: TraceWrite<TraceReference<DecisionResolutionStage>>
    let basis: RuleBasis
    let selection: SelectionOutcome<Access>
}

@Test func substitutedPolicy() async throws {
    enum Substitution: CaseIterable { case sameSite, foreign, skipped, legacy, missingWitness }
    for attack in Substitution.allCases {
        let trial = GateRun([11: 1, 12: 2])
        let operation = trial.operation
        let producer = operation.producer(at: 1)
        let result = try await resolve(producer, fallback: .deny, accepted: false)
        guard case let .recorded(reference) = result.governingRule else { Issue.record("Missing policy"); return }
        let invocation = producer.invocation
        let site = DecisionResolutionStage.acceptancePolicySite
        let category = DecisionResolution.fallback.rawValue
        let actual = try #require(invocation.snapshot().records.first { $0.identity == reference.identity })
        let predecessor: TraceIdentity?
        switch attack {
        case .sameSite:
            let span = invocation.open(SpecificationRuleStage.self, site: site)
            let other = span.flatMap { invocation.finish($0, category: actual.category) }
            guard case let .recorded(alias) = other else { Issue.record("Missing second policy"); return }
            let peer = try #require(invocation.snapshot().records.first { $0.identity == alias.identity })
            #expect(alias.identity != reference.identity)
            #expect(peer.kind == .completed && peer.category == actual.category && peer.site == actual.site)
            #expect(peer.start.sequence > actual.start.sequence)
            predecessor = alias.identity
        case .foreign:
            let retry = try await resolve(operation.producer(at: 2), fallback: .deny, accepted: false)
            guard case let .recorded(other) = retry.governingRule else { Issue.record("Missing retry"); return }
            predecessor = other.identity
        case .skipped:
            let skipped = invocation.point(SpecificationSkippedRuleStage.self, site: site,
                                           category: SpecificationRuleCategory.skipped.rawValue)
            guard case let .recorded(other) = skipped else { Issue.record("Missing skip"); return }
            predecessor = other.identity
        case .legacy: predecessor = nil
        case .missingWitness: predecessor = reference.identity
        }
        let altered = Redirected(origin: invocation.point(DecisionResolutionStage.self,
                                                        category: category, after: predecessor),
                                 basis: attack == .missingWitness ? .required(.lost(.missing)) : result.basis,
                                 selection: result.selection)
        let selected = producer.map(altered, project: { $0.rawValue })
        _ = selected.deliver(to: trial.use(11), through: binding, bind: Command.init,
                             consume: controller, onAbstention: { .open })
        let frozen = operation.close()
        let status = frozen.review(at: 11, under: operation.pins, stage: DecisionResolutionStage.self, policy: governs)
        if attack == .sameSite {
            guard case let .recorded(reference) = altered.origin else { Issue.record("No terminal record"); return }
            let checkpoint = try #require(frozen.record(reference.identity))
            let substitute = try #require(checkpoint.after.flatMap(frozen.record))
            #expect(governs(checkpoint, substitute))
        }
        let missing = attack == .legacy || attack == .missingWitness
        #expect(status == (missing ? .unknownRule : .invalidRule))
        #expect(trial.journal.check(at: 11, operation: operation.pins.operation, expected: .deny) == .agreed)
    }
}

@Test func diagnosticModesKeepTheEngineResult() async throws {
    for tracing in [TraceSession.disabled(), TraceSession(capacity: 0)] {
        let trial = GateRun(tracing: tracing)
        let operation = trial.operation
        let selected = try await decision(operation.producer(at: 1), fallback: .deny, accepted: false)
        let returned = selected.deliver(to: trial.use(11), through: binding, bind: Command.init,
                                        consume: ignoresDecision, onAbstention: { .closed })
        let view = operation.close()
        #expect(returned == .open)
        #expect(trial.journal.check(at: 11, operation: view.pins.operation, expected: .deny) == .wrongReturn)
        #expect(view.review(at: 11, under: view.pins, stage: DecisionResolutionStage.self,
                            policy: governs) == (tracing.isEnabled ? .missingOrigin : .off))
        #expect((view.trace.lossCount > 0) == tracing.isEnabled)
    }
}

@Test func backendFailureStopsBeforeSelection() async throws {
    let trial = GateRun()
    let producer = trial.operation.producer(at: 1)
    let failure = DecisionError.invalidPrediction("private-backend-detail")
    let backend = ClosureDecisionBackend { _ in throw failure }
    await #expect(throws: failure) {
        _ = try await DecisionEngine(backend: backend).choice(
            instructions: "private-query", context: "private-data",
            options: [ChoiceOption(label: Access.deny, description: "Deny"),
                      ChoiceOption(label: Access.allow, description: "Allow")],
            tracing: producer.invocation
        )
    }
    let view = trial.operation.close()
    #expect(!view.trace.records.isEmpty)
    #expect(!view.trace.records.contains { $0.identity.is(DecisionResolutionStage.self) })
    #expect(!String(reflecting: view.trace).contains("private-"))
    #expect(view.pending == [11])
    #expect(trial.journal.samples(at: 11).isEmpty)
}
