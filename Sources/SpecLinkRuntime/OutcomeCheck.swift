/// A witness at the effect boundary, in observer order. The observer owns
/// the scope and slot. A surviving later observation never becomes the first.
public struct EffectObservation<Scope, Effect> {
    public enum Slot: Sendable { case first, later }

    public let scope: Scope
    public let slot: Slot
    public let value: Effect

    public init(scope: Scope, slot: Slot, value: Effect) {
        self.scope = scope
        self.slot = slot
        self.value = value
    }
}

public enum OutcomeAvailability: Sendable { case enabled, disabled }

public enum OutcomeError: Error, Equatable {
    case scopeMismatch, duplicateFirst, firstAfterLater, disabledWithObservations
}

/// A domain rule sees an independently fixed target and one observed effect.
public enum EffectMatch<Reason> {
    case met
    case violated(Reason)
}

public enum OutcomeVerdict<Reason> {
    case met
    case violated(Reason)
    case unknown
    case unavailable

    public var status: String {
        switch self {
        case .met: "met"
        case .violated: "violated"
        case .unknown: "unknown"
        case .unavailable: "unavailable"
        }
    }
}

extension OutcomeVerdict: Equatable where Reason: Equatable {}
extension OutcomeVerdict: Sendable where Reason: Sendable {}

/// Pin a target before the operation, independently of its decision, argument
/// and return. The caller supplies a trusted observer and evidence of explicit
/// disablement. Scope equality checks attribution, not observer authenticity.
public struct OutcomeCheck<Scope: Equatable, Target, Effect, Reason> {
    private let scope: Scope
    private let target: Target
    private let rule: (Target, Effect) -> EffectMatch<Reason>

    public init(scope: Scope, target: Target, rule: @escaping (Target, Effect) -> EffectMatch<Reason>) {
        self.scope = scope
        self.target = target
        self.rule = rule
    }

    /// Validate the entire attempt before evaluating the rule once. A journal
    /// gap is unknown even when later effects independently match the target.
    public func check(_ observations: [EffectObservation<Scope, Effect>],
                      availability: OutcomeAvailability = .enabled) throws(OutcomeError) -> OutcomeVerdict<Reason> {
        guard observations.allSatisfy({ $0.scope == scope }) else { throw .scopeMismatch }
        if availability == .disabled {
            guard observations.isEmpty else { throw .disabledWithObservations }
            return .unavailable
        }
        guard let first = observations.firstIndex(where: { $0.slot == .first }) else { return .unknown }
        guard first == observations.startIndex else { throw .firstAfterLater }
        guard !observations.dropFirst().contains(where: { $0.slot == .first }) else { throw .duplicateFirst }
        switch rule(target, observations[first].value) {
        case .met: return .met
        case .violated(let reason): return .violated(reason)
        }
    }
}

extension OutcomeCheck where Effect: Equatable, Target == Effect, Reason == Effect {
    /// For exact equality, a violation carries the observed value.
    public init(scope: Scope, target: Effect) {
        self.init(scope: scope, target: target) { expected, observed in
            expected == observed ? .met : .violated(observed)
        }
    }
}
