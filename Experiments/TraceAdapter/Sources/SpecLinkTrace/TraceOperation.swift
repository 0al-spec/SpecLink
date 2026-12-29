import Foundation
import SpecificationTrace
import SpecLinkRuntime

public struct TracePins: Hashable, Sendable {
    public let run, build, passport, plan, operation: UUID

    public init(run: UUID, build: UUID, passport: UUID, plan: UUID, operation: UUID) {
        self.run = run
        self.build = build
        self.passport = passport
        self.plan = plan
        self.operation = operation
    }
}

/// A producer supplies one result object, including its own terminal checkpoint.
public protocol Resolution {
    associatedtype Stage
    associatedtype Value
    var origin: TraceWrite<TraceReference<Stage>> { get }
    var selection: SelectionOutcome<Value> { get }
    var basis: RuleBasis { get }
}

/// Independent witness captured where the producer actually reads its rule.
/// The checkpoint's predecessor is a separate observation checked at review.
public enum RuleBasis: Sendable {
    case plain
    case required(TraceWrite<TraceIdentity>)
}

public enum SelectionOutcome<Value> {
    case selected(Value)
    case abstained
}
extension SelectionOutcome: Sendable where Value: Sendable {}

public enum PlainResolution {}
public enum SelectedStage {}
public enum ChoiceStage {}
public enum ArgumentStage {}
public enum ReturnStage {}

public struct Selection<Value> {
    let basis: RuleBasis
    let outcome: SelectionOutcome<Value>
    let origin: TraceWrite<TraceIdentity>
    let projection: SelectionOutcome<TraceWrite<TraceIdentity>>
}

extension Selection: Sendable where Value: Sendable {}

/// One session per operation. Site keys and invocation assignments are fixed
/// before any producer runs. The expected invocation never enters the carrier.
public final class TraceOperation: @unchecked Sendable {
    public let pins: TracePins
    public let session: TraceSession
    let uses: [UInt64: UInt64]
    let producers: [UInt64: TraceInvocation]
    private let observer: TraceInvocation
    private let lock = NSLock()
    private var state = State()

    private struct State {
        var resolutions: [UInt64: TraceIdentity] = [:]
        var links: [UInt64: Association] = [:]
        var duplicates: Set<UInt64> = []
        var closed = false
    }

    public init(pins: TracePins, session: TraceSession, uses: [UInt64: UInt64]) {
        self.pins = pins
        self.session = session
        self.uses = uses
        producers = Dictionary(uniqueKeysWithValues: Set(uses.values).map { ($0, session.invocation()) })
        observer = session.invocation()
    }

    public func producer(at site: UInt64) -> Producer {
        // Undeclared producers get no authority to fulfil a planned use.
        Producer(owner: self, site: site, invocation: producers[site] ?? session.invocation())
    }

    public func use(at site: UInt64, journal: Journal) -> Use {
        Use(owner: self, site: site, journal: journal)
    }

    fileprivate func remember(_ identity: TraceIdentity, at site: UInt64) {
        lock.withLock {
            guard !state.closed, producers[site] != nil else { return }
            if state.resolutions.updateValue(identity, forKey: site) != nil {
                state.duplicates.formUnion(uses.keys.filter { uses[$0] == site })
            }
        }
    }

    func observe<Value>(_ selection: Selection<Value>, at site: UInt64, sample: DecisionSample?) {
        guard session.isEnabled, uses[site] != nil else { return }
        lock.withLock {
            guard !state.closed else { return }
            if case .decision = sample?.point.link, state.links[site] != nil {
                state.duplicates.insert(site)
                return
            }
            guard var link = state.links[site] else {
                state.links[site] = Association(selection, site: site, sample: sample, observer: observer)
                return
            }
            guard let sample else {
                state.duplicates.insert(site)
                return
            }
            link.append(sample, site: site, observer: observer)
            state.links[site] = link
        }
    }

    public func close() -> Handoff {
        lock.withLock {
            state.closed = true
            return Handoff(pins: pins, trace: session.close(), uses: uses, producers: producers,
                           resolutions: state.resolutions, links: state.links, duplicates: state.duplicates)
        }
    }
}

public struct Producer: Sendable {
    fileprivate let owner: TraceOperation
    fileprivate let site: UInt64
    public let invocation: TraceInvocation

    public func choose<Value>(_ decide: () throws -> Value,
                              project: (Value) -> UInt32) rethrows -> Selection<Value> {
        let value = try decide()
        return capture(.selected(value), basis: .plain, from: invocation.point(PlainResolution.self), project: project)
    }

    public func map<Result: Resolution>(_ result: Result,
                                        project: (Result.Value) -> UInt32) -> Selection<Result.Value> {
        capture(result.selection, basis: result.basis, from: result.origin, project: project)
    }

    private func capture<Value, Stage>(_ outcome: SelectionOutcome<Value>, basis: RuleBasis,
                                       from write: TraceWrite<TraceReference<Stage>>,
                                       project: (Value) -> UInt32) -> Selection<Value> {
        let origin = write.map(\.identity)
        if case let .recorded(identity) = origin { owner.remember(identity, at: site) }
        let projection: SelectionOutcome<TraceWrite<TraceIdentity>>
        switch outcome {
        case .abstained: projection = .abstained
        case let .selected(selected):
            projection = .selected(origin.flatMap { identity in
                invocation.point(SelectedStage.self, category: UInt64(project(selected)), after: identity)
                    .map(\.identity)
            })
        }
        return Selection(basis: basis, outcome: outcome, origin: origin, projection: projection)
    }
}
