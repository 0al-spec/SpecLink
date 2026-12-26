import CatalogModel
import Foundation
import XCTest
@testable import ArchitectureBinding

final class EvaluationTests: XCTestCase {
    private typealias Object = [String: Any]
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures")

    private func data(_ name: String) throws -> Data {
        try Data(contentsOf: root.appendingPathComponent(name + ".json"))
    }

    private func object(_ name: String) throws -> Object {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data(name)) as? Object)
    }

    private func bytes(_ object: Object) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: .sortedKeys)
    }

    // Construct raw observations, then independently change the selection, policy or link.
    private func evaluate(split: String = "holdout", missingPolicy: Bool = false, additionalLabels: [String]? = nil,
                          edit: (String, String, inout Object) -> Void = { _, _, _ in },
                          editExtra: (String, String, inout Object) -> Void = { _, _, _ in },
                          target: (inout Object) -> Void = { _ in },
                          policy: (inout Object) -> Void = { _ in },
                          link: (inout Object) -> Void = { _ in },
                          stale: String = "") throws -> Evaluation {
        var experiment: Object = ["comparable": true, "loss": 0, "result": "met"]
        var run = try object("observations")
        run["split"] = split
        let sample = try XCTUnwrap((run["cases"] as? [Object])?.first)
        let points = try XCTUnwrap(sample["before"] as? [Object])
        let extra: [String: String] = ["caseID": "extra", "inputDigest": Catalog.sha256(Data([1])),
                                       "annotationDigest": Catalog.sha256(Data([2]))]
        for arm in ["baseline", "repeat", "variant"] {
            let variant = arm == "variant"
            let control: Object = ["caseID": "swap", "mode": "relief", "planeDigest": run["producerDigest"]!,
                                   "samplesDigest": sample["inputDigest"]!, "initializationDigest": sample["annotationDigest"]!]
            var controls = [control]
            if additionalLabels != nil { controls.append(control.merging(["caseID": "extra"]) { _, new in new }) }
            var record: Object = ["residualScale": variant ? 1.25 : 1, "controls": controls]
            for stage in ["immediate", "final"] {
                var item = sample
                item["origin"] = "direct"
                item["operation"] = arm
                item["invocation"] = "fixture"
                let gate = variant ? [0, 1, 2, 3, 4, 5] : [0, 1, 3, 4]
                let output = variant ? [1, 2, 4] : [0, 1]
                item["after"] = (stage == "immediate" ? gate : output).map { points[$0] }
                edit(arm, stage, &item)
                var cases = [item]
                if let additionalLabels {
                    var second = item.merging(extra) { _, new in new }
                    second["invocation"] = "second"
                    second["after"] = stage == "final" ? [points[0], points[1], points[2]] : points
                    second["backgroundIDs"] = additionalLabels
                    editExtra(arm, stage, &second)
                    cases.append(second)
                }
                run["cases"] = cases
                run["runID"] = arm
                run["afterBoundary"] = stage == "immediate" ? "PlaneGate" : "ColorPlateaus"
                record[stage] = run
            }
            experiment[arm] = record
        }
        let raw = try bytes(experiment)
        var pin = try data("pin")
        if stale == "swift" {
            var address = try object("pin")
            var swift = try XCTUnwrap(address["swift"] as? Object)
            swift["sha256"] = Catalog.sha256(Data())
            address["swift"] = swift
            pin = try bytes(address)
        }
        if missingPolicy { return try Evaluation.evaluate(raw, pin: pin, in: root, inputs: MissingPolicy()) }
        var reviewed = try object("target")
        if additionalLabels != nil {
            var holdout = try XCTUnwrap(reviewed["holdout"] as? [Object])
            holdout.append(extra)
            reviewed["holdout"] = holdout
        }
        target(&reviewed)
        let targetBytes = try bytes(reviewed)
        var limits = try object("policy")
        limits["targetDigest"] = Catalog.sha256(targetBytes)
        policy(&limits)
        let policyBytes = try bytes(limits)
        var selected = try object("run-link")
        selected["targetDigest"] = Catalog.sha256(targetBytes)
        selected["policyDigest"] = Catalog.sha256(policyBytes)
        selected["experimentDigest"] = Catalog.sha256(raw)
        link(&selected)
        let runLink = try bytes(selected)
        let inputs = EvaluationInputs(
            policy: policyBytes, target: targetBytes, runLink: runLink,
            expectedPolicyDigest: Catalog.sha256(stale == "policy" ? pin : policyBytes),
            expectedTargetDigest: Catalog.sha256(stale == "target" ? pin : targetBytes),
            expectedRunLinkDigest: Catalog.sha256(stale == "link" ? pin : runLink)
        )
        return try Evaluation.evaluate(raw, pin: pin, in: root, inputs: inputs)
    }

    private func withheld(_ review: Evaluation, _ reason: Evaluation.Reason,
                          file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(review.outcome, .withheld(reason), file: file, line: line)
        XCTAssertEqual(review.admission, "not_evaluated", file: file, line: line)
        do {
            let fields = try encodableFields(review)
            XCTAssertEqual(fields["result"] as? String, "withheld", file: file, line: line)
            XCTAssertEqual(fields["reason"] as? String, reason.rawValue, file: file, line: line)
            XCTAssertNil(fields["loss"], file: file, line: line)
            XCTAssertNil(fields["removal"], file: file, line: line)
        } catch {
            XCTFail("cannot encode withheld evaluation", file: file, line: line)
        }
    }

    private func encodableFields(_ review: Evaluation) throws -> Object {
        let output = try JSONEncoder().encode(review)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: output) as? Object)
    }

    private func goals(_ review: Evaluation) throws -> (loss: Evaluation.Goal, removal: Evaluation.Goal) {
        guard case let .measured(loss, removal) = review.outcome else {
            throw Catalog.Problem("expected a measured result")
        }
        return (loss, removal)
    }

    func testPinnedExampleAndShareableFields() throws {
        let policy = try object("policy")
        let link = try object("run-link")
        XCTAssertEqual(policy["targetDigest"] as? String, try Catalog.sha256(data("target")))
        XCTAssertEqual(link["policyDigest"] as? String, try Catalog.sha256(data("policy")))
        XCTAssertEqual(link["targetDigest"] as? String, try Catalog.sha256(data("target")))
        let readme = try String(contentsOf: root.deletingLastPathComponent().appendingPathComponent("README.md"),
                                encoding: .utf8)
        let pins = readme.matches(of: #/sha256:[a-f0-9]{64}/#).map { String($0.output) }
        XCTAssertEqual(pins, try ["policy", "target", "run-link"].map { try Catalog.sha256(data($0)) })
        let review = try evaluate()
        XCTAssertEqual(try encodableFields(review)["comparable"] as? Bool, true)
        XCTAssertEqual(review.outcome.result, .met)
        XCTAssertEqual(review.admission, "not_evaluated")
        XCTAssertEqual(try goals(review).loss.numerator, 1)
        XCTAssertEqual(try goals(review).loss.denominator, 2)
        XCTAssertEqual(try goals(review).removal.numerator, 1)
        XCTAssertEqual(try goals(review).removal.denominator, 2)
        let failure = try evaluate(policy: {
            $0["maximumLostOverBaselineCovered"] = ["numerator": 0, "denominator": 1, "inclusive": true]
        })
        let rejected = try evaluate(edit: { arm, _, item in
            if arm == "repeat" { item["after"] = [] }
        })
        for value in [review, failure, rejected, try evaluate(missingPolicy: true), try evaluate(stale: "policy")] {
            let output = try JSONEncoder().encode(value)
            let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: output) as? Object)
            var expected: Set<String> = ["kind", "admission", "trust", "comparable", "result", "reviewDigest"]
            expected.formUnion(value.outcome.result == .withheld ? ["reason"] : ["loss", "removal"])
            XCTAssertEqual(Set(fields.keys), expected)
            XCTAssertEqual(value.trust, "provider_reported")
            XCTAssertTrue(Catalog.isSHA256(value.reviewDigest))
            let text = String(decoding: output, as: UTF8.self)
            for privateValue in ["swap", "Gate.swift", "fixture", "PlaneGate", "baseline", "DepthRegion",
                                 "example-1", try Catalog.sha256(data("pin")), try Catalog.sha256(data("policy")),
                                 try Catalog.sha256(data("target")), try Catalog.sha256(data("run-link"))] {
                XCTAssertFalse(text.contains(privateValue))
            }
        }
    }

    func testIndependentPinsAffectTheReferenceWithoutDisclosure() throws {
        let original = try evaluate()
        let other = try Catalog.sha256(data("pin"))
        var references: Set<String> = [original.reviewDigest]
        for (name, reason) in [("policy", Evaluation.Reason.policyDrift),
                               ("target", .targetDrift), ("link", .reportMismatch)] {
            let changed = try evaluate(stale: name)
            withheld(changed, reason)
            XCTAssertTrue(references.insert(changed.reviewDigest).inserted)
            XCTAssertFalse(String(decoding: try JSONEncoder().encode(changed), as: UTF8.self).contains(other))
        }
        XCTAssertEqual(references.count, 4)
    }

    func testBothLimitsOnInsideOutsideAndNoCompensation() throws {
        for (maximum, minimum, inclusive, lossOK, removalOK) in [
            (2, 2, true, true, true), (2, 2, false, false, false),
            (3, 1, false, true, true), (1, 1, true, false, true), (3, 3, true, true, false)
        ] {
            let review = try evaluate(policy: {
                $0["maximumLostOverBaselineCovered"] = ["numerator": maximum, "denominator": 4, "inclusive": inclusive]
                $0["minimumRemovedOverLabelledInput"] = ["numerator": minimum, "denominator": 4, "inclusive": inclusive]
            })
            XCTAssertEqual(try goals(review).loss.met, lossOK)
            XCTAssertEqual(try goals(review).removal.met, removalOK)
            XCTAssertEqual(review.outcome.result, lossOK && removalOK ? .met : .unmet)
            XCTAssertEqual(review.admission, "not_evaluated")
        }
        let goal = Policy.Limit(numerator: Int.max / 2, denominator: Int.max, inclusive: true)
        XCTAssertFalse(goal.accepts(2, over: 4, ordering: .orderedAscending))
        XCTAssertTrue(goal.accepts(2, over: 4, ordering: .orderedDescending))
    }

    func testPoolCasesBeforeDivisionIncludingExplicitEmptyLabels() throws {
        let pooled = try pooledReview(inclusiveLoss: true, inclusiveRemoval: true)
        XCTAssertEqual(pooled.outcome.result, .met)
        XCTAssertEqual(try goals(pooled).loss, Evaluation.Goal(numerator: 1, denominator: 4, met: true))
        XCTAssertEqual(try goals(pooled).removal, Evaluation.Goal(numerator: 2, denominator: 3, met: true))
        let strictLoss = try pooledReview(inclusiveLoss: false, inclusiveRemoval: true)
        let strictRemoval = try pooledReview(inclusiveLoss: true, inclusiveRemoval: false)
        XCTAssertEqual(strictLoss.outcome.result, .unmet)
        XCTAssertFalse(try goals(strictLoss).loss.met)
        XCTAssertTrue(try goals(strictLoss).removal.met)
        XCTAssertEqual(strictRemoval.outcome.result, .unmet)
        XCTAssertTrue(try goals(strictRemoval).loss.met)
        XCTAssertFalse(try goals(strictRemoval).removal.met)
        let empty = try evaluate(additionalLabels: [])
        XCTAssertEqual(try goals(empty).removal.denominator, 2)
        XCTAssertEqual(empty.outcome.result, .met)
        try withheld(evaluate(additionalLabels: ["6"], edit: { _, _, item in item["backgroundIDs"] = nil },
                              policy: {
                                  $0["maximumLostOverBaselineCovered"] = ["numerator": 0, "denominator": 1,
                                                                         "inclusive": true]
                              }), .missingLabels)
    }

    private func pooledReview(inclusiveLoss: Bool, inclusiveRemoval: Bool) throws -> Evaluation {
        try evaluate(additionalLabels: ["5", "6"], edit: { arm, stage, item in
            item["backgroundIDs"] = ["5"]
            let kept = arm == "variant" ? ["2", "5"] : ["1"]
            if stage == "final" {
                let points = item["before"] as? [Object] ?? []
                item["after"] = points.filter { kept.contains($0["pointID"] as? String ?? "") }
            }
        }, policy: {
            $0["maximumLostOverBaselineCovered"] = ["numerator": 1, "denominator": 4, "inclusive": inclusiveLoss]
            $0["minimumRemovedOverLabelledInput"] = ["numerator": 2, "denominator": 3, "inclusive": inclusiveRemoval]
        })
    }

    func testQuarterAndTwoThirdsLimitsIndependently() throws {
        let ends = (1...8).map { ["pointID": "end-\($0)", "endID": "E\($0)"] }
        let background = (1...6).map { ["pointID": "label-\($0)"] }
        func check(lost: Int, removed: Int, inclusiveLoss: Bool = true, inclusiveRemoval: Bool = true,
                   expected: Evaluation.Result, line: UInt = #line) throws {
            let review = try evaluate(edit: { arm, stage, item in
                item["before"] = ends + background
                item["backgroundIDs"] = background.compactMap { $0["pointID"] }
                if stage == "immediate" {
                    item["after"] = ends + background
                } else if arm == "variant" {
                    item["after"] = Array(ends.dropFirst(lost)) + Array(background.dropFirst(removed))
                } else {
                    item["after"] = ends
                }
            }, policy: {
                $0["maximumLostOverBaselineCovered"] = ["numerator": 1, "denominator": 4, "inclusive": inclusiveLoss]
                $0["minimumRemovedOverLabelledInput"] = ["numerator": 2, "denominator": 3, "inclusive": inclusiveRemoval]
            })
            let rates = try goals(review)
            XCTAssertEqual(rates.loss.numerator, lost, line: line)
            XCTAssertEqual(rates.loss.denominator, 8, line: line)
            XCTAssertEqual(rates.removal.numerator, removed, line: line)
            XCTAssertEqual(rates.removal.denominator, 6, line: line)
            XCTAssertEqual(review.outcome.result, expected, line: line)
        }
        try check(lost: 1, removed: 5, expected: .met)
        try check(lost: 2, removed: 5, expected: .met)
        try check(lost: 3, removed: 5, expected: .unmet)
        try check(lost: 1, removed: 3, expected: .unmet)
        try check(lost: 1, removed: 4, expected: .met)
        try check(lost: 2, removed: 5, inclusiveLoss: false, expected: .unmet)
        try check(lost: 1, removed: 4, inclusiveRemoval: false, expected: .unmet)
    }

    func testSelectedBoundaryAndImprovedRemovalDespiteExcessLoss() throws {
        var criterion = try XCTUnwrap(object("target")["criterion"] as? Object)
        criterion["output"] = "PlaneGate"
        let gate = try evaluate(target: { $0["criterion"] = criterion }, policy: { $0["criterion"] = criterion })
        XCTAssertEqual(try goals(gate).loss.numerator, 0)
        XCTAssertEqual(try goals(gate).removal.numerator, 0)
        XCTAssertEqual(gate.outcome.result, .unmet)
        let review = try evaluate(edit: { arm, stage, item in
            if arm != "variant" && stage == "final" {
                item["after"] = [["pointID": "1", "endID": "A"], ["pointID": "2", "endID": "B"], ["pointID": "5"]]
            }
            if arm == "variant" && stage == "final" { item["after"] = [] }
        })
        XCTAssertEqual(try goals(review).loss.numerator, 2)
        XCTAssertEqual(try goals(review).removal.numerator, 2)
        XCTAssertEqual(try goals(review).removal.met, true)
        XCTAssertEqual(review.outcome.result, .unmet)
    }

    func testReviewAnchorsAndOneCriterion() throws {
        try withheld(evaluate(stale: "policy"), .policyDrift)
        try withheld(evaluate(stale: "target"), .targetDrift)
        try withheld(evaluate(stale: "link"), .reportMismatch)
        try withheld(evaluate(policy: { $0["otherObligation"] = "extra" }), .invalidPolicy)
        try withheld(evaluate(policy: { $0["aggregation"] = "average" }), .invalidPolicy)
        try withheld(evaluate(policy: { $0["version"] = 2 }), .invalidPolicy)
        try withheld(evaluate(policy: { $0["minimumRemovedOverLabelledInput"] = nil }), .invalidPolicy)
        try withheld(evaluate(policy: {
            $0["maximumLostOverBaselineCovered"] = ["numerator": 0, "denominator": 0, "inclusive": false]
        }), .invalidPolicy)
        let criterion = try XCTUnwrap(object("target")["criterion"] as? Object)
        try withheld(evaluate(target: { $0["criteria"] = [criterion, criterion] }), .invalidTarget)
        for key in ["specID", "workspace", "operation", "obligation", "binding", "revision",
                    "passportDigest", "planDigest", "declarationDigest", "pointer", "output"] {
            var changed = criterion
            if key.hasSuffix("Digest") { changed[key] = Catalog.sha256(Data()) }
            else if key == "pointer" { changed[key] = "/acceptance/1" }
            else if key == "revision" { changed[key] = String(repeating: "a", count: 40) }
            else if key == "output" { changed[key] = "PlaneGate" }
            else { changed[key] = "other" }
            try withheld(evaluate(target: { $0["criterion"] = changed }), .criterionMismatch)
        }
        for pointer in ["/acceptance/01", "/acceptance/0/", "/acceptance/-1", "criterion"] {
            var changed = criterion
            changed["pointer"] = pointer
            try withheld(evaluate(target: { $0["criterion"] = changed }), .invalidTarget)
        }
    }

    func testStaleBindingStopsReplayBeforeEvaluation() throws {
        XCTAssertThrowsError(try evaluate(stale: "swift")) { error in
            XCTAssertTrue(String(describing: error).contains("stale swift"), "\(error)")
        }
    }

    func testOneOperationCannotIdentifyTwoArmsEvenWithDistinctInvocations() throws {
        let review = try evaluate(edit: { arm, _, item in
            if arm == "baseline" || arm == "repeat" {
                item["operation"] = "runtime-17"
                item["invocation"] = "hit-" + arm
            }
        }, link: {
            $0["baseline"] = "runtime-17"
            $0["repeat"] = "runtime-17"
        })
        XCTAssertEqual(try encodableFields(review)["comparable"] as? Bool, true)
        withheld(review, .observationMismatch)
    }

    func testSubstitutingOneCaseOperationAtBothBoundariesWithholdsVerdict() throws {
        let operations = ["baseline": "runtime-17", "repeat": "runtime-39", "variant": "runtime-82"]
        func run(substitute: Bool) throws -> Evaluation {
            try evaluate(additionalLabels: ["5", "6"], edit: { arm, _, item in
                item["operation"] = operations[arm]
            }, editExtra: { arm, _, second in
                if substitute && arm == "repeat" { second["operation"] = "runtime-93" }
            }, link: { link in
                for (arm, id) in operations { link[arm] = id }
            })
        }
        XCTAssertEqual(try run(substitute: false).outcome.result, .met)
        let swapped = try run(substitute: true)
        XCTAssertEqual(try encodableFields(swapped)["comparable"] as? Bool, true)
        withheld(swapped, .observationMismatch)
    }

    func testContextDriftAndDirectObservation() throws {
        for key in ["matching", "metricVersion", "beforeBoundary", "reportKind", "build", "device", "revision"] {
            try withheld(evaluate(target: { $0[key] = "other" }), .contextMismatch)
        }
        try withheld(evaluate(target: { $0["variantScale"] = 1.5 }), .contextMismatch)
        try withheld(evaluate(target: { $0["pinDigest"] = Catalog.sha256(Data()) }), .contextMismatch)
        try withheld(evaluate(link: { $0["experimentDigest"] = Catalog.sha256(Data()) }), .reportMismatch)
        try withheld(evaluate(link: { $0["operation"] = "other" }), .reportMismatch)
        try withheld(evaluate(link: { $0["baseline"] = "variant"; $0["variant"] = "baseline" }), .observationMismatch)
        try withheld(evaluate(edit: { arm, _, item in
            if arm == "repeat" { item["operation"] = "other" }
        }), .observationMismatch)
        try withheld(evaluate(edit: { _, _, item in
            item["origin"] = "reconstructed"
            item["operation"] = nil
            item["invocation"] = nil
        }), .observationMismatch)
    }

    func testHoldoutRequiresCompleteDeclaredIndependentInputsAndAnnotations() throws {
        for split in ["tuning", "diagnostic", "Holdout"] { try withheld(evaluate(split: split), .invalidHoldout) }
        let sample = try XCTUnwrap((object("target")["holdout"] as? [Object])?.first)
        let tuning = try XCTUnwrap((object("target")["tuning"] as? [Object])?.first)
        for key in ["inputDigest", "annotationDigest", "caseID"] {
            var overlap = tuning
            overlap[key] = sample[key]
            try withheld(evaluate(target: { $0["tuning"] = [overlap] }), .invalidHoldout)
            if key != "caseID" {
                try withheld(evaluate(edit: { _, _, item in item[key] = tuning[key] }), .invalidHoldout)
            }
        }
        try withheld(evaluate(target: { $0["tuning"] = [] }), .invalidHoldout)
        try withheld(evaluate(target: { $0["holdout"] = [sample, sample] }), .invalidHoldout)
        try withheld(evaluate(target: { $0["holdout"] = [sample, tuning] }), .invalidHoldout)
        try withheld(evaluate(additionalLabels: ["5", "6"], target: { $0["holdout"] = [sample] }), .invalidHoldout)
    }

    func testMissingPolicyIncompatibleComparisonOrUnavailableRates() throws {
        try withheld(evaluate(missingPolicy: true), .missingPolicy)
        let changedRepeat = try evaluate(edit: { arm, _, item in
            if arm == "repeat" { item["after"] = [] }
        })
        XCTAssertEqual(try encodableFields(changedRepeat)["comparable"] as? Bool, false)
        withheld(changedRepeat, .incompatible)
        let review = try evaluate(missingPolicy: true, edit: { arm, _, item in
            if arm == "repeat" { item["after"] = [] }
        })
        XCTAssertEqual(try encodableFields(review)["comparable"] as? Bool, false)
        withheld(review, .incompatible)
        try withheld(evaluate(edit: { _, _, item in item["backgroundIDs"] = nil }), .missingLabels)
        try withheld(evaluate(edit: { _, _, item in item["backgroundIDs"] = [] }), .zeroDenominator)
        try withheld(evaluate(edit: { _, stage, item in
            if stage == "final" { item["after"] = [] }
        }), .zeroDenominator)
    }
}
