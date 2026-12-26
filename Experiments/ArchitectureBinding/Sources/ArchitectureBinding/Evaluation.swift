import CatalogModel
import Foundation

protocol PolicyReview {
    var reviewReferences: [String] { get }
    func resolve(for report: Experiment.Report) throws(Evaluation.Reason) -> (Policy, MeasurementTarget, RunLink)
}

struct MissingPolicy: PolicyReview {
    let reviewReferences: [String] = []

    func resolve(for report: Experiment.Report) throws(Evaluation.Reason) -> (Policy, MeasurementTarget, RunLink) {
        throw .missingPolicy
    }
}

/// Caller-supplied review pins and a separate post-run selection of the M7 export.
struct EvaluationInputs: PolicyReview {
    let policy, target, runLink: Data
    let expectedPolicyDigest, expectedTargetDigest, expectedRunLinkDigest: String

    var reviewReferences: [String] {
        let actual = [policy, target, runLink].map(Catalog.sha256)
        let expected = [expectedPolicyDigest, expectedTargetDigest, expectedRunLinkDigest]
        // Even a malformed caller pin occupies one fixed-size field.
        return actual + expected.map { Catalog.sha256(Data($0.utf8)) }
    }

    // Reject extra fields (e.g. a second criterion or unsupported overrides)
    // even when the caller supplies the digest of the extended document.
    private func document<T: Codable>(_ type: T.Type, _ bytes: Data) throws -> T {
        let value = try CheckedJSON.decode(type, from: bytes)
        let original = try JSONSerialization.jsonObject(with: bytes) as? NSDictionary
        let known = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? NSDictionary
        guard let original, let known, original == known else { throw Catalog.Problem("unknown fields") }
        return value
    }

    func resolve(for report: Experiment.Report) throws(Evaluation.Reason) -> (Policy, MeasurementTarget, RunLink) {
        guard Catalog.sha256(policy) == expectedPolicyDigest else { throw .policyDrift }
        guard Catalog.sha256(target) == expectedTargetDigest else { throw .targetDrift }
        guard let limits = try? document(Policy.self, policy), limits.valid else { throw .invalidPolicy }
        guard let reviewed = try? document(MeasurementTarget.self, target),
              reviewed.version == 1, reviewed.criterion.valid else { throw .invalidTarget }
        guard limits.targetDigest == expectedTargetDigest, limits.criterion == reviewed.criterion else {
            throw .criterionMismatch
        }
        guard Catalog.sha256(runLink) == expectedRunLinkDigest,
              let selected = try? document(RunLink.self, runLink), selected.version == 1,
              selected.policyDigest == expectedPolicyDigest, selected.targetDigest == expectedTargetDigest,
              selected.operation == reviewed.criterion.operation,
              selected.experimentDigest == report.experimentDigest else { throw .reportMismatch }
        return (limits, reviewed, selected)
    }
}

/// Export only pooled counts and opaque references. Keep detailed M7 diagnostics local.
struct Evaluation: Encodable {
    enum Result: String, Encodable { case met, unmet, withheld }
    enum Reason: String, Error, Encodable {
        case incompatible = "incompatible_comparison"
        case missingPolicy = "missing_policy"
        case reportMismatch = "report_mismatch"
        case policyDrift = "policy_drift"
        case targetDrift = "target_drift"
        case invalidPolicy = "invalid_policy"
        case invalidTarget = "invalid_target"
        case criterionMismatch = "criterion_mismatch"
        case contextMismatch = "context_mismatch"
        case invalidHoldout = "invalid_holdout"
        case observationMismatch = "observation_mismatch"
        case missingLabels = "missing_labels"
        case zeroDenominator = "zero_denominator"
    }

    struct Goal: Encodable, Equatable {
        let numerator, denominator: Int
        let met: Bool
    }

    enum Outcome: Encodable, Equatable {
        case measured(loss: Goal, removal: Goal)
        case withheld(Reason)

        var result: Result {
            switch self {
            case let .measured(loss, removal): loss.met && removal.met ? .met : .unmet
            case .withheld: .withheld
            }
        }

        private enum Key: CodingKey { case result, comparable, loss, removal, reason }

        func encode(to encoder: Encoder) throws {
            var fields = encoder.container(keyedBy: Key.self)
            try fields.encode(result, forKey: .result)
            try fields.encode(self != .withheld(.incompatible), forKey: .comparable)
            switch self {
            case let .measured(loss, removal):
                try fields.encode(loss, forKey: .loss)
                try fields.encode(removal, forKey: .removal)
            case let .withheld(reason):
                try fields.encode(reason, forKey: .reason)
            }
        }
    }

    let kind = "criterion_evaluation"
    let admission = "not_evaluated"
    let trust = "provider_reported"
    let reviewDigest: String
    let outcome: Outcome

    private enum Key: CodingKey { case kind, admission, trust, reviewDigest }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: Key.self)
        try fields.encode(kind, forKey: .kind)
        try fields.encode(admission, forKey: .admission)
        try fields.encode(trust, forKey: .trust)
        try fields.encode(reviewDigest, forKey: .reviewDigest)
        try outcome.encode(to: encoder)
    }

    static func evaluate(_ bytes: Data, pin: Data, in root: URL, inputs: any PolicyReview) throws -> Self {
        let selection = try CheckedJSON.decode(Binding.self, from: pin).check(in: root)
        let (experiment, report) = try Experiment.replay(bytes, at: selection)
        let references = ["SpecLink.criterion_evaluation.v1", Catalog.sha256(pin), report.experimentDigest] +
            inputs.reviewReferences
        let digest = Catalog.sha256(Data(references.joined(separator: "\n").utf8))
        guard case let .comparable(deltas) = report.result else {
            return Evaluation(reviewDigest: digest, outcome: .withheld(.incompatible))
        }
        do {
            let (policy, target, runLink) = try inputs.resolve(for: report)
            guard target.matches(experiment.baseline.immediate, pin: pin, report: report) else {
                throw Reason.contextMismatch
            }
            guard target.includesOnlyHoldout(experiment.baseline.immediate) else { throw Reason.invalidHoldout }
            // M7 has paired both boundaries and fixed all inputs and context across arms.
            guard runLink.covers(experiment) else { throw Reason.observationMismatch }
            let counts = target.criterion.output.aggregate(in: deltas)
            return try Evaluation(reviewDigest: digest, outcome: apply(policy, to: counts))
        } catch let reason as Reason {
            return Evaluation(reviewDigest: digest, outcome: .withheld(reason))
        }
    }

    private static func apply(_ policy: Policy, to counts: OutputComparison.Aggregate) throws(Reason) -> Outcome {
        let covered = counts.baseline.covered
        let removed: Int
        let labelled: Int
        switch counts.variant.backgroundRemoval {
        case let .fraction(n, d): (removed, labelled) = (n, d)
        case .missingLabels: throw .missingLabels
        case .zeroDenominator: throw .zeroDenominator
        case .missingBoundary: throw .incompatible
        }
        guard covered > 0, labelled > 0 else { throw .zeroDenominator }
        let preserves = policy.maximumLostOverBaselineCovered.accepts(counts.lost, over: covered, ordering: .orderedAscending)
        let removes = policy.minimumRemovedOverLabelledInput.accepts(removed, over: labelled, ordering: .orderedDescending)
        return .measured(loss: Goal(numerator: counts.lost, denominator: covered, met: preserves),
                         removal: Goal(numerator: removed, denominator: labelled, met: removes))
    }
}
