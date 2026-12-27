import Foundation
import SpecLink

/// Local, single-copy profile. Jobs may finish in either order.
enum DeliveryPolicy: Codable, Equatable, Sendable {
    case oneWrite
    case allowOldRefusal(current: Int)

    func permitsRefusal(of generation: Int) -> Bool {
        guard case .allowOldRefusal(let current) = self else { return false }
        return generation < current
    }
}

struct DeliveryJob: Codable, Equatable, Sendable {
    let id, dispatch, receiver: UUID
    let generation: Int
    let policy: DeliveryPolicy
}

/// The application carries this identity on the message. The plan's address,
/// the address here and the receiver's own identity are independent witnesses.
struct DeliveryMessage: Equatable, Sendable {
    let run, operation, dispatch, address: UUID
    let generation: Int
}

private extension DeliveryMessage {
    func sharesDispatch(with other: Self) -> Bool {
        run == other.run && operation == other.operation && dispatch == other.dispatch
    }
}

struct DeliveryID: Hashable, Sendable {
    let run, operation, id: UUID
}

enum DeliveryEvent: Equatable, Sendable {
    case caller(run: UUID, job: UUID, choice: DecisionReference<DecisionPoint.Choice>)
    case sample(run: UUID, DecisionSample)
    case offer(argument: DecisionReference<DecisionPoint.Argument>, message: DeliveryMessage)
    case discard(DeliveryMessage)
    case read(DeliveryMessage, id: DeliveryID, code: UInt32)
    case filter(read: DeliveryID)
    case entry(read: DeliveryID, invocation: DeliveryID, receiver: UUID, code: UInt32)
    case refusal(invocation: DeliveryID)
    case write(invocation: DeliveryID)
}

struct DeliveryFinding: Equatable, Sendable {
    enum Boundary: Int, Sendable {
        case plan, caller, decision, argument, dispatch, output, read, entry, effect
    }

    enum Reason: Comparable, Sendable {
        case missing, brokenLink, binding, receiver, duplicate, conflict, prohibited, invalidProjection
        case mismatch(expected: UInt32, observed: UInt32)
    }

    let boundary: Boundary
    let reason: Reason
}

enum DeliveryStop: Hashable, Sendable {
    case declined, discarded, filtered, refused, written
}

/// Only approved codes and receiver identities may leave the local journal.
/// Read and invocation IDs are scoped by the report's run and operation.
enum DeliveryFact<Value: Hashable & Sendable>: Hashable, Sendable {
    case absent, withheld, observed(Value)
}

struct DeliveryTrace: Equatable, Sendable {
    struct Read: Hashable, Sendable {
        let id: UUID
        let code: DeliveryFact<UInt32>
    }

    struct Entry: Hashable, Sendable {
        let read, invocation: UUID
        let receiver: DeliveryFact<UUID>
        let code: DeliveryFact<UInt32>
        let effects: Set<DeliveryStop>
    }

    var decision: DeliveryFact<UInt32> = .absent
    var argument: DeliveryFact<UInt32> = .absent
    var dispatch: DeliveryFact<UUID> = .absent
    var address: DeliveryFact<UUID> = .absent
    var accepted: DeliveryFact<Bool> = .absent
    var reads = Set<Read>()
    var entries = Set<Entry>()
}

struct DeliveryResult: Equatable, Sendable {
    let trace: DeliveryTrace
    let job: UUID
    let applications: Int
    let lastLinked: DeliveryFinding.Boundary
    let witnesses: Set<DeliveryStop>
    let findings: [DeliveryFinding]

    enum Endpoint: Equatable {
        case unknown, conflicting, observed(DeliveryStop)
    }

    var endpoint: Endpoint {
        if witnesses.count > 1 || findings.contains(where: { $0.reason == .conflict }) { return .conflicting }
        guard let witness = witnesses.first else { return .unknown }
        return .observed(witness)
    }

    var status: UseReport.Status {
        findings.reduce(.consistent) {
            $0.including($1.reason == .missing ? .missingEvidence : .inconsistent)
        }
    }
}

struct DeliveryReport: Equatable, Sendable {
    let mode = "provider_reported"
    let admission = "not_evaluated"
    let source: ReceiverPlan.Target
    let run, operation: UUID
    let jobs: [DeliveryResult]
    let unlinked: Int

    var status: UseReport.Status {
        jobs.reduce(.consistent) { $0.including($1.status) }
    }
}

extension DeliveryPlan {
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
            return $0.boundary.rawValue < $1.boundary.rawValue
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
    private mutating func sample<T>(_ boundary: Boundary, _ match: (DecisionSample) -> T?) -> T? {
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

    private mutating func caller() -> DecisionReference<DecisionPoint.Choice>? {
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

    private mutating func send() -> (DeliveryMessage, UInt32?)? {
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

    private mutating func offered(_ argument: DecisionReference<DecisionPoint.Argument>) -> DeliveryMessage? {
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

    private mutating func receive(_ offer: (DeliveryMessage, UInt32?)) {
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
