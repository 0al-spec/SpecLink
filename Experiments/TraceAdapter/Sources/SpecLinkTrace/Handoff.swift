import Foundation
import SpecificationTrace
import SpecLinkRuntime

/// Local diagnostic copy, bounded to one native call per declared use.
/// A copy never counts as an accepted journal sample.
public struct Association: Sendable {
    public let basis: RuleBasis
    public let origin: TraceWrite<TraceIdentity>
    public let projection: SelectionOutcome<TraceWrite<TraceIdentity>>
    public private(set) var samples: [DecisionSample] = []
    public private(set) var marks: [TraceIdentity] = []

    init<Value>(_ selection: Selection<Value>, site: UInt64, sample: DecisionSample?, observer: TraceInvocation) {
        basis = selection.basis
        origin = selection.origin
        projection = selection.projection
        if let sample { append(sample, site: site, observer: observer) }
    }

    mutating func append(_ sample: DecisionSample, site: UInt64, observer: TraceInvocation) {
        guard samples.count < 3 else { return }
        samples.append(sample)
        guard case let .selected(source) = projection else { return }
        let previous = marks.last ?? source.fold(recorded: { $0 }, lost: { _ in nil })
        let id: TraceWrite<TraceIdentity>
        switch sample.point.link {
        case .decision:
            id = observer.point(ChoiceStage.self, site: site, category: UInt64(sample.code), after: previous).map(\.identity)
        case .input:
            id = observer.point(ArgumentStage.self, site: site, category: UInt64(sample.code), after: previous).map(\.identity)
        case .output:
            id = observer.point(ReturnStage.self, site: site, category: UInt64(sample.code), after: previous).map(\.identity)
        }
        if case let .recorded(id) = id { marks.append(id) }
    }
}

public enum AssociationStatus: String, Sendable {
    case off, pending, missingOrigin, invalidOrigin, unknownRule, invalidRule, replay, abstained
    case missingProjection, changedDecision, invalidCall, partial, linked
}

public struct Handoff: Sendable {
    public let pins: TracePins
    public let trace: TraceSnapshot
    let uses: [UInt64: UInt64]
    let producers: [UInt64: TraceInvocation]
    let resolutions: [UInt64: TraceIdentity]
    public internal(set) var links: [UInt64: Association]
    let duplicates: Set<UInt64>

    public var pending: Set<UInt64> {
        trace.isEnabled ? Set(uses.keys).subtracting(links.keys) : []
    }

    public func review<Stage>(at site: UInt64, under expected: TracePins, stage: Stage.Type,
                              policy: (TraceRecord, TraceRecord?) -> Bool) -> AssociationStatus {
        guard expected == pins, let producer = uses[site], let invocation = producers[producer] else {
            return .invalidOrigin
        }
        guard trace.isEnabled else { return .off }
        guard !duplicates.contains(site) else { return .replay }
        guard let link = links[site] else { return .pending }
        guard case let .recorded(origin) = link.origin else { return .missingOrigin }
        guard invocation.owns(origin), origin.is(stage), resolutions[producer] == origin,
              let resolution = record(origin), resolution.kind == .point else { return .invalidOrigin }
        switch link.basis {
        case .plain:
            guard resolution.after == nil, policy(resolution, nil) else { return .invalidRule }
        case let .required(witness):
            guard let predecessor = resolution.after, case let .recorded(actual) = witness else {
                return .unknownRule
            }
            guard predecessor == actual, invocation.owns(actual), let rule = record(actual),
                  rule.kind == .completed, policy(resolution, rule) else { return .invalidRule }
        }
        guard case let .selected(write) = link.projection else {
            return link.samples.isEmpty ? .abstained : .invalidCall
        }
        guard case let .recorded(projection) = write, let selected = record(projection) else {
            return .missingProjection
        }
        guard projection.is(SelectedStage.self), invocation.owns(projection), selected.after == origin else {
            return .invalidOrigin
        }
        guard let first = link.samples.first, case let .decision(choice) = first.point.link,
              choice.operationID == pins.operation else { return .invalidCall }
        guard !links.contains(where: { key, other in
            guard key != site, case let .decision(peer) = other.samples.first?.point.link else { return false }
            return peer.callID == choice.callID || peer.eventID == choice.eventID
        }) else { return .replay }
        guard selected.category == UInt64(first.code) else { return .changedDecision }
        var previous = projection
        for (index, sample) in link.samples.enumerated() {
            guard index < link.marks.count, let point = record(link.marks[index]) else { return .partial }
            guard point.site == site, point.after == previous, point.category == UInt64(sample.code) else { return .invalidCall }
            switch (index, sample.point.link) {
            case (0, .decision) where point.identity.is(ChoiceStage.self): break
            case (1, .input) where point.identity.is(ArgumentStage.self),
                 (2, .output) where point.identity.is(ReturnStage.self):
                guard sample.point.follows(link.samples[index - 1].point) else { return .invalidCall }
            default: return .invalidCall
            }
            previous = point.identity
        }
        return link.samples.count == 3 ? .linked : .partial
    }

    public func record(_ identity: TraceIdentity) -> TraceRecord? {
        trace.records.first { $0.identity == identity }
    }
}
