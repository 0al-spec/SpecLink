import Foundation
import SpecLinkRuntime
import SpecLinkTrace
import SpecificationTrace

public enum Access: UInt32, Sendable { case deny = 1, allow = 2 }
public enum Gate: UInt32, Sendable { case closed = 10, open = 20 }
public struct Command {
    public let access: Access
    public init(_ access: Access) { self.access = access }
}

public func controller(_ command: Command) -> Gate { command.access == .deny ? .closed : .open }
public func ignoresDecision(_: Command) -> Gate { .open }
public func stuck(_: Command) -> Gate { .closed }

public let binding = Binding<Access, Command, Gate>(
    decision: { $0.rawValue }, input: { $0.access.rawValue }, output: { $0.rawValue }
)

public struct GateRun: Sendable {
    public let operation: TraceOperation
    public let journal: GateJournal

    public init(_ uses: [UInt64: UInt64] = [11: 1], tracing: TraceSession = TraceSession(),
                journal: GateJournal = GateJournal()) {
        let pins = TracePins(run: UUID(), build: UUID(), passport: UUID(), plan: UUID(), operation: UUID())
        operation = TraceOperation(pins: pins, session: tracing, uses: uses)
        self.journal = journal
    }

    public func use(_ site: UInt64) -> Use {
        operation.use(at: site, journal: journal.sink(at: site))
    }
}

public enum Finding: String, Sendable {
    case missingDecision, wrongDecision, missingInput, wrongInput, missingReturn, wrongReturn, agreed
}

/// Separate bounded sink and independent access table. A rejected offer does
/// not remove the original references from the remaining samples.
public final class GateJournal: @unchecked Sendable {
    private let lock = NSLock()
    private var calls: [UInt64: [DecisionSample]] = [:]
    private var losses = 0
    private let loseArgument: Bool

    public init(loseArgument: Bool = false) { self.loseArgument = loseArgument }

    public var drops: Int { lock.withLock { losses } }

    public func samples(at site: UInt64) -> [DecisionSample] {
        lock.withLock { calls[site, default: []] }
    }

    func sink(at site: UInt64) -> Journal {
        Journal(offer: { sample in
            if case .input = sample.point.link, self.loseArgument { return false }
            return self.lock.withLock {
                guard self.calls[site, default: []].count < 3 else { return false }
                self.calls[site, default: []].append(sample)
                return true
            }
        }, dropped: { _ in self.lock.withLock { self.losses += 1 } })
    }

    public func check(at site: UInt64, operation: UUID, expected: Access) -> Finding {
        let events = samples(at: site)
        guard let choice = events.first, case let .decision(ref) = choice.point.link,
              ref.operationID == operation else { return .missingDecision }
        guard choice.code == expected.rawValue else { return .wrongDecision }
        guard events.count >= 2, events[1].point.follows(choice.point) else { return .missingInput }
        guard events[1].code == choice.code else { return .wrongInput }
        guard events.count == 3, events[2].point.follows(events[1].point) else { return .missingReturn }
        let required: Gate = expected == .deny ? .closed : .open
        return events[2].code == required.rawValue ? .agreed : .wrongReturn
    }
}
