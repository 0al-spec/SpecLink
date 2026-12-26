import CatalogModel
import Foundation
import XCTest
@testable import ArchitectureBinding

final class ComparisonTests: XCTestCase {
    private typealias Object = [String: Any]
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures")

    private func compare(scale: Double = 1.25, edit: (String, String, inout Object) -> Void = { _, _, _ in },
                         control: (String, inout Object) -> Void = { _, _ in },
                         context: (String, String, inout Object) -> Void = { _, _, _ in }) throws -> Experiment.Report {
        let pin = try CheckedJSON.decode(Binding.self, from: Data(contentsOf: root.appendingPathComponent("pin.json")))
        let data = try Data(contentsOf: root.appendingPathComponent("observations.json"))
        let run = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? Object)
        let item = try XCTUnwrap((run["cases"] as? [Object])?.first)
        let input = try XCTUnwrap(item["before"] as? [Object])
        var experiment = Object()
        for name in ["baseline", "repeat", "variant"] {
            var arm: Object = ["residualScale": name == "variant" ? scale : 1]
            var row: Object = ["caseID": "swap", "mode": "relief", "planeDigest": run["producerDigest"]!,
                               "samplesDigest": item["inputDigest"]!, "initializationDigest": item["annotationDigest"]!]
            control(name, &row)
            var other = row
            other["caseID"] = "other"
            arm["controls"] = [row, other]
            for stage in ["immediate", "final"] {
                var export = run
                export["runID"] = name
                export["afterBoundary"] = stage == "immediate" ? "PlaneGate" : "ColorPlateaus"
                var sample = item
                let gate = name == "variant" ? [0, 1, 2, 3, 4, 5] : [0, 1, 3, 4]
                let output = name == "variant" ? [1, 2, 4] : [0, 1]
                sample["after"] = (stage == "immediate" ? gate : output).map { input[$0] }
                if name == "repeat" { sample["before"] = Array(input.reversed()) }
                var unchanged = sample
                unchanged["caseID"] = "other"
                unchanged["after"] = [input[0]]
                edit(name, stage, &sample)
                export["cases"] = name == "variant" ? [unchanged, sample] : [sample, unchanged]
                context(name, stage, &export)
                arm[stage] = export
            }
            experiment[name] = arm
        }
        let bytes = try JSONSerialization.data(withJSONObject: experiment)
        let report = try Experiment.compare(bytes, at: pin.check(in: root))
        XCTAssertEqual(report.experimentDigest, Catalog.sha256(bytes))
        return report
    }

    private func incompatible(_ report: Experiment.Report, _ field: String,
                              file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertFalse(report.comparable, file: file, line: line)
        XCTAssertTrue(report.incompatibleFields.contains { $0.hasSuffix("." + field) },
                      "\(report.incompatibleFields)", file: file, line: line)
        let data = try JSONEncoder().encode(report)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? Object)
        XCTAssertNil(json["origin"], file: file, line: line)
        XCTAssertNil(json["deltas"], file: file, line: line)
        XCTAssertNil(json["improvement"], file: file, line: line)
        XCTAssertEqual(report.admission, "not_evaluated", file: file, line: line)
    }

    func testPerCaseOutputSwapsAndPooledBackground() throws {
        let report = try compare()
        let result = try XCTUnwrap(report.deltas)
        XCTAssertEqual(result.immediate.aggregate.baseline.covered, 3)
        XCTAssertEqual(result.immediate.aggregate.variant.covered, 4)
        XCTAssertEqual(result.immediate.aggregate.variant.duplicates, 1)
        XCTAssertEqual(result.immediate.aggregate.variant.unmatched, 2)
        XCTAssertEqual(result.origin, .reconstructed)
        XCTAssertEqual(result.immediate.aggregate.gained, 1)
        XCTAssertEqual(result.immediate.aggregate.change.points, 2)
        XCTAssertEqual(result.immediate.aggregate.change.duplicates, 0)
        XCTAssertEqual(result.immediate.aggregate.change.unmatched, 1)
        let swap = try XCTUnwrap(result.final.cases.last)
        XCTAssertEqual(swap.caseID, "swap")
        XCTAssertEqual(swap.lost, ["A"])
        XCTAssertEqual(swap.gained, ["C"])
        XCTAssertEqual(swap.baselineRemoval, .fraction(2, 2))
        XCTAssertEqual(swap.variantRemoval, .fraction(1, 2))
        XCTAssertEqual(result.final.aggregate.baseline.covered, 3)
        XCTAssertEqual(result.final.aggregate.variant.covered, 3)
        XCTAssertEqual(result.final.aggregate.baseline.backgroundRemoval, .fraction(4, 4))
        XCTAssertEqual(result.final.aggregate.variant.backgroundRemoval, .fraction(3, 4))
        XCTAssertEqual(result.final.aggregate.lost, 1)
        XCTAssertEqual(result.final.aggregate.gained, 1)
    }

    func testAnnotationAndMissingBoundariesWithholdBothDeltas() throws {
        let report = try compare { arm, stage, item in
            if arm == "variant" {
                item["annotationDigest"] = item["inputDigest"]
                if stage == "final" { item["after"] = nil }
            }
        }
        try incompatible(report, "annotationDigest")
        try incompatible(report, "after")
        try incompatible(compare { _, _, item in item["before"] = nil }, "before")
    }

    func testRepeatAndGateCompareIDsEvenWhenCountsMatch() throws {
        for stage in ["immediate", "final"] {
            try incompatible(compare { arm, boundary, item in
                guard arm == "repeat", boundary == stage else { return }
                var points = item["after"] as? [Object] ?? []
                points[points.count - 1] = stage == "immediate" ? ["pointID": "6"] : ["pointID": "4", "endID": "B"]
                item["after"] = points
            }, "after")
        }
        try incompatible(compare { arm, stage, item in
            if arm == "variant", stage == "immediate" {
                item["after"] = [["pointID": "1", "endID": "A"], ["pointID": "2", "endID": "B"],
                                 ["pointID": "3", "endID": "C"], ["pointID": "5"]]
            }
        }, "monotonicity")
        try incompatible(compare(scale: 0.75), "monotonicity")
        for value in [-1.0, 0.0, 1.0] { try incompatible(compare(scale: value), "residualScale") }
    }

    func testFixedContextAndCaseInputs() throws {
        let report = try compare(control: { name, row in
            if name == "variant" {
                row["mode"] = "plane"
                row["samplesDigest"] = row["planeDigest"]
                row["initializationDigest"] = row["planeDigest"]
            }
        }, context: { name, stage, run in
            if name == "variant", stage == "final" {
                run["os"] = "changed"
                run["matching"] = "changed"
                run["split"] = "changed"
                run["exclusions"] = ["new"]
                run["producerDigest"] = "sha256:" + String(repeating: "d", count: 64)
                run["afterBoundary"] = "elsewhere"
            }
        })
        for field in ["mode", "samplesDigest", "initializationDigest", "os", "matching",
                      "split", "exclusions", "producerDigest", "afterBoundary"] {
            try incompatible(report, field)
        }
        try incompatible(compare(control: { name, row in
            if name == "variant" { row["planeDigest"] = row["samplesDigest"] }
        }), "planeDigest")
        try incompatible(compare(control: { _, row in row["mode"] = "plane" }), "mode")
        try incompatible(compare(context: { name, _, run in
            if name == "variant" { run["cases"] = (run["cases"] as? [Object]).map { Array($0.prefix(1)) } }
        }), "caseID")
    }

    func testInvalidFilterOutputsAndDirectReferences() throws {
        try incompatible(compare { _, stage, item in
            if stage == "final" { item["after"] = [["pointID": "6"]] }
        }, "after.pointID")
        try incompatible(compare { _, _, item in item["after"] = [["pointID": "new"]] }, "after.pointID")
        try incompatible(compare { _, _, item in
            item["origin"] = "direct"
            item["operation"] = "one"
            item["invocation"] = "copied"
        }, "directReference")
        try incompatible(compare { name, stage, item in
            item["origin"] = "direct"
            item["operation"] = name
            item["invocation"] = stage
        }, "invocation")
    }

    func testOriginsAndIndependentReplays() throws {
        let mixed = try compare { name, _, item in
            item["origin"] = "direct"
            item["operation"] = name
            item["invocation"] = "hit"
        }
        try incompatible(mixed, "origin")
        try incompatible(compare(context: { _, _, run in run["runID"] = "same" }), "runID")
        try incompatible(compare(context: { name, _, run in
            guard name == "variant", var binding = run["binding"] as? Object else { return }
            binding["selector"] = "PlaneGate"
            run["binding"] = binding
        }), "binding")
    }

    func testMissingLabelsAndEmptyOutputs() throws {
        let report = try compare { _, _, item in
            item["backgroundIDs"] = nil
            item["after"] = []
        }
        let totals = try XCTUnwrap(report.deltas?.final.aggregate)
        XCTAssertEqual(totals.variant.backgroundRemoval, .missingLabels)
        XCTAssertNil(totals.baseline.removedBackground)
        XCTAssertEqual(totals.variant.points, 1)
    }
}
