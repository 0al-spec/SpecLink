import Foundation
import SpecLink
import SpecTesting
import Testing
@testable import ParcelKit

private struct Metered: TemplateReading {
    let reader: any TemplateReading
    let journal: Journal

    func load(for service: Service) throws -> Template {
        journal.reads.withLock { $0 += 1 }
        return try reader.load(for: service)
    }
}

private enum ExpectedJob {
    case refused
    case printed(Service, Mark)
}

private enum Trial: String, CaseIterable {
    case priority, ordinary, cache, twoPieces, masked, wrongReturn, refusal

    var reader: any TemplateReading {
        switch self {
        case .cache: RemoteTemplates(state: .current)
        case .masked: RemoteTemplates(state: .alteredJob)
        case .wrongReturn: RemoteTemplates(state: .alteredReturn)
        case .refusal: RemoteTemplates(state: .unavailable)
        default: selectedTemplates()
        }
    }

    // Fixed independently of chooseService and all journal samples.
    var request: ParcelOrder { .init(priority: self != .ordinary, pieces: self == .twoPieces ? 2 : 1) }
    var choice: Service { self == .ordinary ? .standard : .express }
    var seededChoice: Bool {
        #if SEEDED_CHOICE
        self == .twoPieces
        #else
        false
        #endif
    }

    var expected: ExpectedJob {
        if seededChoice { return .printed(.standard, .standard) }
        return switch self {
        case .refusal: .refused
        case .ordinary: .printed(.standard, .standard)
        case .masked: .printed(.standard, .express)
        case .wrongReturn: .printed(.express, .standard)
        default: .printed(.express, .express)
        }
    }
}

@Test func printsExpress() throws {
    #expect(ParcelProof.test.code == DispatchSpec.priorityMark.code)
    #expect(ParcelProof.choice.concept == ParcelProof.argument.concept)
    #expect(ParcelProof.argument.field == DispatchSpec.consumerRole.field)
    #expect(try dispatch(.init(priority: true, pieces: 2), templates: selectedTemplates()) ==
            (Trial.twoPieces.seededChoice ? .standard : .express))
}

@Test(.verifies(DispatchSpec.priorityMark))
func parity() throws {
    for trial in Trial.allCases {
        for mode in Mode.allCases {
            let journal = Journal()
            let expected = trial.choice
            let provider = Metered(reader: trial.reader, journal: journal)
            let outcome: RunOutcome
            do {
                let result = try RendererEntry.$received.withValue({ actual in
                    journal.inputWitness.withLock { $0.append(actual) }
                }) {
                    try RendererEntry.$projected.withValue({
                        journal.projections.withLock { $0 += 1 }
                    }) {
                        try dispatch(trial.request, templates: provider, recording: journal.recording(mode))
                    }
                }
                outcome = .printed(result)
            } catch ReadError.refused {
                outcome = .refused
            }
            let finding = journal.explain(expected: expected, outcome: outcome)
            let actual = journal.inputWitness.withLock { $0 }
            let codes = journal.samples.withLock { $0.map(\.code) }
            let drops = journal.dropped.withLock { $0 }
            let reads = journal.reads.withLock { $0 }
            let projections = journal.projections.withLock { $0 }
            switch trial.expected {
            case .refused:
                #expect(actual.isEmpty)
                #expect(outcome == .refused)
            case let .printed(first, returned):
                #expect(actual == [first])
                #expect(outcome == .printed(returned))
            }
            let refused = outcome == .refused
            #expect(reads == 1)
            #expect(projections == (mode == .disabled || refused ? 0 : 1))
            #expect(drops.count == (mode == .loseArgument && !refused ? 1 : 0))
            if mode == .disabled {
                #expect(codes.isEmpty)
                #expect(finding.transfer == "missing_evidence")
                #expect(finding.choice == "unknown")
            } else {
                #expect(finding.choice == (trial.seededChoice ? "violated" : "met"))
                if refused {
                    #expect(finding.transfer == "refused")
                    #expect(codes.count == 1)
                } else if mode == .loseArgument {
                    #expect(finding.transfer == "missing_evidence")
                    #expect(finding.first == "consumer_input")
                    #expect(codes.count == 2)
                } else if trial == .masked || trial == .wrongReturn {
                    #expect(finding.transfer == "inconsistent")
                    #expect(finding.first == (trial == .masked ? "consumer_input" : "output"))
                } else {
                    #expect(finding.transfer == "consistent")
                }
            }
            let fields = [trial.rawValue, mode.rawValue, String(describing: actual), String(describing: outcome),
                          String(reads), String(projections), String(describing: codes), String(drops.count),
                          finding.choice, finding.transfer, finding.first]
            try journal.describe(trial: trial.rawValue, mode: mode, outcome: outcome, finding: finding)
            print("PARCEL|" + fields.joined(separator: "|"))
        }
    }
}

@Test func equalReturnFromAnotherCallCannotClearMaskedInputOrRepairLoss() throws {
    for mode in [Mode.record, .loseArgument] {
        let first = Journal()
        let second = Journal()
        let order = ParcelOrder(priority: true, pieces: 1)
        let provider = RemoteTemplates(state: .alteredJob)
        let received: @Sendable (Service) -> Void = { service in
            first.inputWitness.withLock { $0.append(service) }
        }
        let mark = try RendererEntry.$received.withValue(received) {
            try dispatch(order, templates: provider, recording: first.recording(mode))
        }
        let sameMark = try dispatch(order, templates: provider, recording: second.recording(mode))
        #expect(mark == sameMark)
        let replacement = try #require(second.samples.withLock { $0.last })
        first.samples.withLock { $0[$0.count - 1] = replacement }
        #expect(first.explain(expected: .express, outcome: .printed(mark)).transfer == "broken_chain")
    }
}
