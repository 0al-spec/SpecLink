import Foundation
import XCTest
@testable import ArchitectureBinding

final class SummaryTests: XCTestCase {
    private typealias Object = [String: Any]
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures")

    private func fixture() throws -> Object {
        let bytes = try Data(contentsOf: root.appendingPathComponent("observations.json"))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? Object)
    }

    private func summary(_ input: Object, compare: Bool = false) throws -> Object {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try JSONSerialization.data(withJSONObject: input).write(to: file)
        let args = ["tool", root.path, root.appendingPathComponent("pin.json").path, "--summary"]
        let bytes = try execute(args + (compare ? ["--compare"] : []) + [file.path])
        let report = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? Object)
        XCTAssertEqual(report["admission"] as? String, "not_evaluated")
        try checkFields(report)
        return report
    }

    private func checkFields(_ value: Any) throws {
        let keys: Set<String> = [
            "kind", "admission", "groups", "origin", "caseCount", "missingBefore", "missingAfter",
            "before", "after", "points", "covered", "duplicates", "unmatched", "lost", "gained",
            "loss", "backgroundRemoval", "numerator", "denominator", "unavailable", "comparable",
            "immediate", "final", "baseline", "variant", "change", "removedBackground"
        ]
        let strings = ["observation_summary", "comparison_summary", "direct", "reconstructed",
                       "not_evaluated", "missing_labels", "missing_boundary", "zero_denominator"]
        if let object = value as? Object {
            XCTAssertTrue(Set(object.keys).isSubset(of: keys))
            try object.values.forEach(checkFields)
        } else if let list = value as? [Any] {
            try list.forEach(checkFields)
        } else if let text = value as? String {
            XCTAssertTrue(strings.contains(text))
        } else {
            XCTAssertTrue(value is NSNumber)
        }
    }

    func testObservationSummarySeparatesOriginsAndPoolsCaseLocalCounts() throws {
        var run = try fixture()
        let first = try XCTUnwrap((run["cases"] as? [Object])?.first)
        var direct = first
        direct["origin"] = "direct"
        direct["operation"] = "private-operation"
        direct["invocation"] = "private-invocation"
        direct["caseID"] = "private-case"
        var second = first
        second["caseID"] = "other"
        second["after"] = []
        run["cases"] = [first, direct, second]
        let report = try summary(run)
        let groups = try XCTUnwrap(report["groups"] as? [Object])
        XCTAssertEqual(groups.compactMap { $0["origin"] as? String }, ["direct", "reconstructed"])
        XCTAssertEqual(groups[0]["loss"] as? [String: Int], ["numerator": 1, "denominator": 3])
        XCTAssertEqual(groups[1]["loss"] as? [String: Int], ["numerator": 4, "denominator": 6])
        XCTAssertEqual(groups[1]["backgroundRemoval"] as? [String: Int], ["numerator": 3, "denominator": 4])
        XCTAssertEqual((groups[1]["before"] as? Object)?["duplicates"] as? Int, 2)
        XCTAssertEqual((groups[1]["after"] as? Object)?["unmatched"] as? Int, 1)
    }

    func testObservationSummaryDistinguishesMissingAndEmpty() throws {
        var run = try fixture()
        var item = try XCTUnwrap((run["cases"] as? [Object])?.first)
        func group() throws -> Object {
            run["cases"] = [item]
            return try XCTUnwrap((summary(run)["groups"] as? [Object])?.first)
        }
        item["after"] = nil
        let missing = try group()
        XCTAssertNil(missing["after"])
        XCTAssertNil(missing["lost"])
        XCTAssertEqual(missing["missingAfter"] as? Int, 1)
        XCTAssertEqual(missing["loss"] as? [String: String], ["unavailable": "missing_boundary"])
        item["after"] = []
        item["backgroundIDs"] = nil
        let empty = try group()
        XCTAssertEqual(empty["loss"] as? [String: Int], ["numerator": 3, "denominator": 3])
        XCTAssertEqual(empty["backgroundRemoval"] as? [String: String], ["unavailable": "missing_labels"])
        item["backgroundIDs"] = []
        item["before"] = []
        let zero = try group()
        for key in ["loss", "backgroundRemoval"] {
            let rate = try XCTUnwrap(zero[key] as? Object)
            XCTAssertEqual(rate["unavailable"] as? String, "zero_denominator")
            XCTAssertEqual(rate["denominator"] as? Int, 0)
        }
        item["before"] = nil
        let noInput = try group()
        XCTAssertNil(noInput["before"])
        XCTAssertEqual(noInput["missingBefore"] as? Int, 1)
        XCTAssertEqual((noInput["after"] as? Object)?["points"] as? Int, 0)
        XCTAssertEqual(noInput["backgroundRemoval"] as? [String: String], ["unavailable": "missing_boundary"])
    }

    func testPartialOriginWithholdsUnobservedChangesAndRetainsCompleteCounts() throws {
        var run = try fixture()
        let first = try XCTUnwrap((run["cases"] as? [Object])?.first)
        var partial = first
        partial["caseID"] = "partial"
        partial["after"] = nil
        run["cases"] = [first, partial]
        let group = try XCTUnwrap((summary(run)["groups"] as? [Object])?.first)
        XCTAssertEqual((group["before"] as? Object)?["points"] as? Int, 12)
        XCTAssertEqual(group["missingAfter"] as? Int, 1)
        for key in ["after", "lost", "gained"] { XCTAssertNil(group[key]) }
        for key in ["loss", "backgroundRemoval"] {
            XCTAssertEqual(group[key] as? [String: String], ["unavailable": "missing_boundary"])
        }
    }

    private func comparison(drift: Bool = false) throws -> Object {
        let run = try fixture()
        let item = try XCTUnwrap((run["cases"] as? [Object])?.first)
        let points = try XCTUnwrap(item["before"] as? [Object])
        let control: Object = [
            "caseID": try XCTUnwrap(item["caseID"]), "mode": "relief",
            "planeDigest": try XCTUnwrap(run["producerDigest"]),
            "samplesDigest": try XCTUnwrap(item["inputDigest"]),
            "initializationDigest": try XCTUnwrap(item["annotationDigest"])
        ]
        var experiment = Object()
        for name in ["baseline", "repeat", "variant"] {
            let variant = name == "variant"
            var arm: Object = ["controls": [control], "residualScale": variant ? 1.25 : 1]
            for stage in ["immediate", "final"] {
                var export = run
                export["runID"] = name
                export["afterBoundary"] = stage == "immediate" ? "PlaneGate" : "ColorPlateaus"
                var row = item
                let gate = variant ? points : [points[0], points[1], points[3], points[4]]
                let final = variant ? [points[1], points[2], points[4]] : [points[0], points[1]]
                row["after"] = stage == "immediate" ? gate : final
                if drift && variant { row["annotationDigest"] = item["inputDigest"] }
                export["cases"] = [row]
                arm[stage] = export
            }
            experiment[name] = arm
        }
        return try summary(experiment, compare: true)
    }

    func testComparisonSummaryPublishesBothAggregatesAndRemovalFractions() throws {
        let report = try comparison()
        XCTAssertEqual(report["comparable"] as? Bool, true)
        XCTAssertEqual(report["origin"] as? String, "reconstructed")
        XCTAssertEqual((report["immediate"] as? Object)?["gained"] as? Int, 1)
        let final = try XCTUnwrap(report["final"] as? Object)
        XCTAssertEqual(final["lost"] as? Int, 1)
        XCTAssertEqual(final["gained"] as? Int, 1)
        for (arm, count) in [("baseline", 2), ("variant", 1)] {
            let total = try XCTUnwrap(final[arm] as? Object)
            XCTAssertEqual(total["backgroundRemoval"] as? [String: Int], ["numerator": count, "denominator": 2])
        }
    }

    func testIncompatibleComparisonSummaryWithholdsDetailsAndCounts() throws {
        let report = try comparison(drift: true)
        XCTAssertEqual(report["comparable"] as? Bool, false)
        XCTAssertEqual(Set(report.keys), ["kind", "comparable", "admission"])
    }
}
