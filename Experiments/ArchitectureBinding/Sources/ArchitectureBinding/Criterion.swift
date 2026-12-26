import CatalogModel
import Foundation

/// One reviewed obligation and one acceptance item in the pinned spec.
struct Criterion: Codable, Equatable {
    enum Output: String, Codable {
        case plane = "PlaneGate"
        case color = "ColorPlateaus"

        func aggregate(in comparison: Experiment.Deltas) -> OutputComparison.Aggregate {
            switch self {
            case .plane: comparison.immediate.aggregate
            case .color: comparison.final.aggregate
            }
        }
    }

    enum Scope: String, Codable { case directObservation = "direct_observation" }

    let passportDigest, planDigest, obligation, binding: String
    let workspace, specID, revision, declarationDigest, pointer, operation: String
    let requiredScope: Scope
    let output: Output

    var valid: Bool {
        Catalog.isSHA256(passportDigest) && Catalog.isSHA256(planDigest) &&
        Catalog.isSHA256(declarationDigest) && revision.wholeMatch(of: #/[0-9a-f]{40}/#) != nil &&
        [obligation, binding, workspace, specID, operation].allSatisfy {
            !$0.isEmpty && $0 == $0.trimmingCharacters(in: .whitespacesAndNewlines)
        } && pointer.wholeMatch(of: #/\/acceptance\/(0|[1-9][0-9]*)/#) != nil
    }
}

/// Local declarations fixed independently of the measured outcomes.
struct MeasurementTarget: Codable {
    struct Sample: Codable, Hashable {
        let caseID, inputDigest, annotationDigest: String

        init(_ item: Observation) {
            caseID = item.caseID
            inputDigest = item.inputDigest
            annotationDigest = item.annotationDigest
        }
    }

    let version: Int
    let criterion: Criterion
    let pinDigest, producerDigest, reportKind: String
    let build, revision, device, os, configuration: String
    let toolVersion, metricVersion, matching, beforeBoundary: String
    let exclusions: [String]
    let variantScale: Double
    let holdout, tuning: [Sample]

    func matches(_ run: ObservationRun, pin: Data, report: Experiment.Report) -> Bool {
        pinDigest == Catalog.sha256(pin) &&
        reportKind == report.kind && variantScale == report.residualScales["variant"] &&
        producerDigest == run.producerDigest && build == run.build && revision == run.revision &&
        device == run.device && os == run.os && configuration == run.configuration &&
        metricVersion == run.metricVersion && matching == run.matching && toolVersion == run.toolVersion &&
        beforeBoundary == run.beforeBoundary && exclusions.sorted() == run.exclusions.sorted()
    }

    func includesOnlyHoldout(_ run: ObservationRun) -> Bool {
        guard run.split == "holdout", !holdout.isEmpty, !tuning.isEmpty,
              Set(holdout) == Set(run.cases.map(Sample.init)) else { return false }
        let declared = holdout + tuning
        return declared.allSatisfy {
            !$0.caseID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            Catalog.isSHA256($0.inputDigest) && Catalog.isSHA256($0.annotationDigest)
        } && Set(declared.map(\.caseID)).count == declared.count &&
            Set(declared.map(\.inputDigest)).count == declared.count &&
            Set(holdout.map(\.annotationDigest)).isDisjoint(with: tuning.map(\.annotationDigest))
    }
}

/// The producer allocates one fresh operation per arm after the review.
struct RunLink: Codable {
    let version: Int
    let policyDigest, targetDigest, experimentDigest: String
    let operation: String
    let baseline, `repeat`, variant: String

    func covers(_ experiment: Experiment) -> Bool {
        guard Set([baseline, self.repeat, variant]).count == 3 else { return false }
        for (arm, expected) in [(experiment.baseline, baseline), (experiment.repeat, self.repeat),
                                (experiment.variant, variant)] {
            guard arm.immediate.cases.allSatisfy({ $0.origin == .direct && $0.operation == expected }) else {
                return false
            }
        }
        return true
    }
}

/// V1 fixes both the direction and the denominator of each required goal.
struct Policy: Codable {
    enum Aggregation: String, Codable { case pooledCaseCounts = "pooled_case_counts_v1" }

    struct Limit: Codable {
        let numerator, denominator: Int
        let inclusive: Bool

        var valid: Bool { denominator > 0 && (0...denominator).contains(numerator) }

        func accepts(_ numerator: Int, over denominator: Int, ordering: ComparisonResult) -> Bool {
            // Exact cross-products even for policy denominators near Int.max.
            let left = numerator.multipliedFullWidth(by: self.denominator)
            let right = self.numerator.multipliedFullWidth(by: denominator)
            if left == right { return inclusive }
            return ordering == .orderedAscending ? left < right : left > right
        }
    }

    let version: Int
    let criterion: Criterion
    let targetDigest: String
    let aggregation: Aggregation
    let maximumLostOverBaselineCovered, minimumRemovedOverLabelledInput: Limit

    var valid: Bool {
        version == 1 && criterion.valid && Catalog.isSHA256(targetDigest) &&
        maximumLostOverBaselineCovered.valid && minimumRemovedOverLabelledInput.valid
    }
}
