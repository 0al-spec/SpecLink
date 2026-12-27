import Foundation
import SpecLink

/// Local, single-copy profile. Jobs may finish in either order.
public enum DeliveryPolicy: Codable, Equatable, Sendable {
    case oneWrite
    case allowOldRefusal(current: Int)

    func permitsRefusal(of generation: Int) -> Bool {
        guard case .allowOldRefusal(let current) = self else { return false }
        return generation < current
    }
}

public struct DeliveryJob: Codable, Equatable, Sendable {
    public let id, dispatch, receiver: UUID
    public let generation: Int
    public let policy: DeliveryPolicy

    /// Describe one pinned assignment. The host validates the whole set before review.
    public init(id: UUID, dispatch: UUID, receiver: UUID, generation: Int, policy: DeliveryPolicy) {
        self.id = id
        self.dispatch = dispatch
        self.receiver = receiver
        self.generation = generation
        self.policy = policy
    }
}

private extension DeliveryEnvelope {
    func sharesDispatch(with other: Self) -> Bool {
        run == other.run && operation == other.operation && dispatch == other.dispatch
    }
}

public struct DeliveryFinding: Encodable, Equatable, Sendable {
    public enum Boundary: String, Encodable, CaseIterable, Sendable {
        case plan, caller, decision, argument, dispatch, output, read, entry, effect

        fileprivate var order: Int { Self.allCases.prefix { $0 != self }.count }
    }

    public enum Reason: Comparable, Encodable, Sendable {
        case missing, brokenLink, binding, receiver, duplicate, conflict, prohibited, invalidProjection
        case mismatch(expected: UInt32, observed: UInt32)
    }

    public let boundary: Boundary
    public let reason: Reason
}

public enum DeliveryStop: String, Encodable, Sendable {
    case declined, discarded, filtered, refused, written
}

/// Only approved codes and receiver identities may leave the local journal.
/// Read and invocation IDs are scoped by the report's run and operation.
public enum DeliveryFact<Value: Hashable & Sendable>: Hashable, Sendable {
    case absent, withheld, observed(Value)
}

public struct DeliveryTrace: Encodable, Equatable, Sendable {
    public struct Read: Encodable, Hashable, Sendable {
        public let id: UUID
        public let code: DeliveryFact<UInt32>
    }

    public struct Entry: Encodable, Hashable, Sendable {
        public let read, invocation: UUID
        public let receiver: DeliveryFact<UUID>
        public let code: DeliveryFact<UInt32>
        public let effects: Set<DeliveryStop>
    }

    public fileprivate(set) var decision: DeliveryFact<UInt32> = .absent
    public fileprivate(set) var argument: DeliveryFact<UInt32> = .absent
    public fileprivate(set) var dispatch: DeliveryFact<UUID> = .absent
    public fileprivate(set) var address: DeliveryFact<UUID> = .absent
    public fileprivate(set) var accepted: DeliveryFact<Bool> = .absent
    public fileprivate(set) var reads = Set<Read>()
    public fileprivate(set) var entries = Set<Entry>()
}

public struct DeliveryResult: Encodable, Equatable, Sendable {
    public let trace: DeliveryTrace
    public let job: UUID
    public let applications: Int
    public let lastLinked: DeliveryFinding.Boundary
    public let witnesses: Set<DeliveryStop>
    public let findings: [DeliveryFinding]

    public enum Endpoint: Encodable, Equatable, Sendable {
        case unknown, conflicting, observed(DeliveryStop)
    }

    public var endpoint: Endpoint {
        if witnesses.count > 1 || findings.contains(where: { $0.reason == .conflict }) { return .conflicting }
        guard let witness = witnesses.first else { return .unknown }
        return .observed(witness)
    }

    public var status: UseReport.Status {
        findings.reduce(.consistent) {
            $0.including($1.reason == .missing ? .missingEvidence : .inconsistent)
        }
    }
}

public struct DeliveryReport: Encodable, Equatable, Sendable {
    public let schemaVersion = 1
    public let mode = "provider_reported"
    public let admission = "not_evaluated"
    public let source: ReceiverPlan.Target
    public let run, operation: UUID
    public let jobs: [DeliveryResult]
    public let unlinked: Int

    public var status: UseReport.Status {
        jobs.reduce(.consistent) { $0.including($1.status) }
    }
}

extension DeliveryPlan {
    /// Review one scoped journal in the request's job order.
    public func review(journal: DeliveryJournal) throws -> DeliveryReport {
        try journal.validateReferences()
        return review(events: journal.events)
    }

    func review(events: [DeliveryEvent]) -> DeliveryReport {
        // This profile has one copy per dispatch. Invocation IDs distinguish
        // executions. A second copy of the same witness changes nothing.
        var journal: [DeliveryEvent] = []
        for event in events where !journal.contains(event) { journal.append(event) }
        var unmatched = Set(journal.indices)
        let results = jobs.map { job in
            var check = DeliveryCheck(plan: self, job: job, events: journal)
            let result = check.review()
            unmatched.subtract(check.used)
            return result
        }
        return DeliveryReport(source: source, run: run, operation: operation,
                              jobs: results, unlinked: unmatched.count)
    }
}

/// Traversal follows references, not the order in which probes reached the
/// journal. The return is a sibling of the receiver trace; it may race the read.
private struct DeliveryCheck {
    typealias Boundary = DeliveryFinding.Boundary
    typealias Reason = DeliveryFinding.Reason
    let plan: DeliveryPlan
    let job: DeliveryJob
    let events: [DeliveryEvent]
    var trace = DeliveryTrace()
    var used = Set<Int>()
    var findings: [DeliveryFinding] = []
    var witnesses = Set<DeliveryStop>()
    var writes = Set<DeliveryID>()
    var last: Boundary = .plan

    mutating func review() -> DeliveryResult {
        if let message = send() { receive(message) }
        if writes.count > 1 { record(.effect, .duplicate) }
        let ordered = findings.sorted {
            if $0.boundary == $1.boundary { return $0.reason < $1.reason }
            return $0.boundary.order < $1.boundary.order
        }
        return DeliveryResult(trace: trace, job: job.id, applications: writes.count, lastLinked: last,
                              witnesses: witnesses, findings: ordered)
    }

    private mutating func record(_ boundary: Boundary, _ reason: Reason) {
        let issue = DeliveryFinding(boundary: boundary, reason: reason)
        if !findings.contains(issue) { findings.append(issue) }
    }

    private mutating func collect<T>(_ match: (DeliveryEvent) -> T?) -> [T] {
        var values: [T] = []
        for (index, event) in events.enumerated() {
            if let value = match(event) {
                used.insert(index)
                values.append(value)
            }
        }
        return values
    }

    /// Ambiguous links have no preferred first record.
    private mutating func unique<T>(_ boundary: Boundary, _ match: (DeliveryEvent) -> T?) -> T? {
        let values = collect(match)
        guard values.count == 1 else {
            record(boundary, values.isEmpty ? .missing : .conflict)
            return nil
        }
        return values[0]
    }

    private mutating func projection(_ value: UInt32, at boundary: Boundary, after prior: UInt32? = nil) -> UInt32? {
        guard plan.codes.contains(value) else {
            record(boundary, .invalidProjection)
            return nil
        }
        if let prior, prior != value { record(boundary, .mismatch(expected: prior, observed: value)) }
        return value
    }

    /// A copied reference in another run contradicts the scope even when
    /// the local sample is absent. Do not pair by equal values or call order.
    private mutating func sample<T>(_ boundary: Boundary, _ match: (DeliverySample) -> T?) -> T? {
        let local = plan.run
        if events.contains(where: { event in
            if case .sample(let run, let sample) = event { return run != local && match(sample) != nil }
            return false
        }) { record(boundary, .brokenLink) }
        return unique(boundary) { event in
            if case .sample(local, let sample) = event { return match(sample) }
            return nil
        }
    }

    private mutating func caller() -> DeliveryReference<DecisionPoint.Choice>? {
        let id = job.id
        let run = plan.run, operation = plan.operation
        guard let choice = unique(.caller, { event in
            if case .caller(run, id, let choice) = event, choice.operationID == operation { return choice }
            return nil
        }) else {
            if events.contains(where: { event in
                guard case .caller(let scope, id, let ref) = event, scope != run || ref.operationID != operation
                else { return false }
                return events.contains { local in
                    if case .sample(run, let point) = local, case .decision(ref) = point.point.link { return true }
                    return false
                }
            }) { record(.caller, .brokenLink) }
            return nil
        }
        guard !events.contains(where: { event in
            if case .caller(run, let other, choice) = event { return other != id }
            return false
        }) else {
            record(.caller, .brokenLink)
            return nil
        }
        last = .caller
        return choice
    }

    private mutating func send() -> (DeliveryEnvelope, UInt32?)? {
        guard let choice = caller() else { return nil }
        let observed: UInt32? = sample(.decision) { sample in
            if case .decision(choice) = sample.point.link {
                return sample.code
            }
            return nil
        }
        let decision = observed.flatMap { projection($0, at: .decision) }
        if observed != nil {
            trace.decision = decision.map { .observed($0) } ?? .withheld
            last = .decision
        }
        guard let (argument, code) = sample(.argument, { sample in
            if case .input(let ref, after: choice) = sample.point.link {
                return (ref, sample.code)
            }
            return nil
        }) else { return nil }
        let input = projection(code, at: .argument, after: decision)
        trace.argument = input.map { .observed($0) } ?? .withheld
        if last == .decision { last = .argument }
        let output: UInt32? = sample(.output) { sample in
            if case .output(_, after: argument) = sample.point.link {
                return sample.code
            }
            return nil
        }
        if let output { trace.accepted = output > 1 ? .withheld : .observed(output == 1) }
        if output == 0 {
            witnesses.insert(.declined)
            record(.output, .prohibited)
        } else if let output, output != 1 { record(.output, .invalidProjection) }

        guard let message = offered(argument) else { return nil }
        return (message, input)
    }

    private mutating func offered(_ argument: DeliveryReference<DecisionPoint.Argument>) -> DeliveryEnvelope? {
        let run = plan.run, operation = plan.operation
        guard let message = unique(.dispatch, { event in
            if case .offer(argument, let message) = event { return message }
            return nil
        }) else {
            if events.contains(where: { event in
                if case .offer(let other, let observed) = event {
                    return other != argument && observed.run == run && observed.operation == operation && observed.dispatch == job.dispatch
                }
                return false
            }) { record(.dispatch, .brokenLink) }
            return nil
        }
        guard message.run == run, message.operation == plan.operation else {
            record(.dispatch, .brokenLink)
            return nil
        }
        guard !events.contains(where: { event in
            if case .offer(let other, let candidate) = event {
                return other != argument && message.sharesDispatch(with: candidate)
            }
            return false
        }) else {
            record(.dispatch, .conflict)
            return nil
        }
        if message.dispatch != job.dispatch || message.address != job.receiver ||
           message.generation != job.generation {
            record(.dispatch, .binding)
        }
        trace.dispatch = plan.jobs.contains { $0.dispatch == message.dispatch } ? .observed(message.dispatch) : .withheld
        trace.address = panel(message.address)
        if last == .argument { last = .dispatch }
        return message
    }

    private mutating func receive(_ offer: (DeliveryEnvelope, UInt32?)) {
        let (message, input) = offer
        if events.contains(where: { event in
            switch event {
            case .read(let observed, _, _), .discard(let observed):
                return message.sharesDispatch(with: observed) && observed != message
            default: return false
            }
        }) { record(.read, .binding) }
        let discarded = collect { event -> Bool? in
            if case .discard(message) = event { return true }
            return nil
        }
        let reads = collect { event -> (DeliveryID, UInt32)? in
            if case .read(message, let id, let code) = event { return (id, code) }
            return nil
        }
        if !discarded.isEmpty {
            witnesses.insert(.discarded)
            record(.read, .prohibited)
        }
        if witnesses.contains(.declined) && (!discarded.isEmpty || !reads.isEmpty) {
            record(.read, .conflict)
        }
        if !discarded.isEmpty && !reads.isEmpty { record(.read, .conflict) }
        if reads.isEmpty && witnesses.isEmpty { record(.read, .missing) }
        if Set(reads.map { $0.0 }).count > 1 { record(.read, .duplicate) }
        for (read, code) in reads {
            guard local(read) else {
                record(.read, .brokenLink)
                continue
            }
            let value = projection(code, at: .read, after: input)
            trace.reads.insert(.init(id: read.id, code: value.map { .observed($0) } ?? .withheld))
            // Contradictory observations of a single read cannot both be
            // predecessors of an invocation, even when its value matches one.
            guard !events.contains(where: { event in
                if case .read(let other, read, let value) = event { return other != message || value != code }
                return false
            }) else {
                record(.read, .conflict)
                continue
            }
            if last == .dispatch { last = .read }
            enter(read, value: value)
        }
    }

    private func local(_ id: DeliveryID) -> Bool {
        id.run == plan.run && id.operation == plan.operation
    }

    private mutating func enter(_ read: DeliveryID, value: UInt32?) {
        let filtered = collect { event -> Bool? in
            if case .filter(read) = event { return true }
            return nil
        }
        let entries = collect { event -> (DeliveryID, UUID, UInt32)? in
            if case .entry(read, let invocation, let receiver, let code) = event {
                return (invocation, receiver, code)
            }
            return nil
        }
        if !filtered.isEmpty {
            witnesses.insert(.filtered)
            record(.entry, .prohibited)
            if !entries.isEmpty { record(.entry, .conflict) }
        } else if entries.isEmpty { record(.entry, .missing) }
        if Set(entries.map { $0.0 }).count > 1 { record(.entry, .duplicate) }
        for (invocation, receiver, code) in entries {
            guard local(invocation) else {
                record(.entry, .brokenLink)
                continue
            }
            let ambiguous = events.contains { event in
                if case .entry(let parent, invocation, let panel, let value) = event {
                    return parent != read || panel != receiver || value != code
                }
                return false
            }
            if ambiguous { record(.entry, .conflict) }
            if receiver != job.receiver { record(.entry, .receiver) }
            let input = projection(code, at: .entry, after: value)
            if !ambiguous && last == .read { last = .entry }
            let effects = ambiguous ? Set<DeliveryStop>() : effect(invocation)
            trace.entries.insert(.init(read: read.id, invocation: invocation.id, receiver: panel(receiver),
                                       code: input.map { .observed($0) } ?? .withheld, effects: effects))
        }
    }

    private func panel(_ id: UUID) -> DeliveryFact<UUID> {
        plan.jobs.contains { $0.receiver == id } ? .observed(id) : .withheld
    }

    private mutating func effect(_ invocation: DeliveryID) -> Set<DeliveryStop> {
        let outcomes = collect { event -> DeliveryStop? in
            if case .write(invocation) = event { return .written }
            if case .refusal(invocation) = event { return .refused }
            return nil
        }
        guard !outcomes.isEmpty else {
            let crossed = events.contains { event in
                switch event {
                case .write(let other), .refusal(let other):
                    guard other.id == invocation.id else { return false }
                    return !events.contains { candidate in
                        if case .entry(_, other, _, _) = candidate { return true }
                        return false
                    }
                default: return false
                }
            }
            record(.effect, crossed ? .brokenLink : .missing)
            return []
        }
        if last == .entry { last = .effect }
        witnesses.formUnion(outcomes)
        if outcomes.contains(.written) { writes.insert(invocation) }
        if outcomes.contains(.refused), !job.policy.permitsRefusal(of: job.generation) {
            record(.effect, .prohibited)
        }
        if outcomes.count > 1 { record(.effect, .conflict) }
        return Set(outcomes)
    }
}
