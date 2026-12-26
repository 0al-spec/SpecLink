import CatalogModel
import Foundation
import XCTest
@testable import ArchitectureBinding

final class ObservationTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures")

    private func fixture(_ edit: (inout [String: Any]) -> Void = { _ in }) throws -> ObservationRun {
        let data = try Data(contentsOf: root.appendingPathComponent("observations.json"))
        var run = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let items = try XCTUnwrap(run["cases"] as? [[String: Any]])
        var item = try XCTUnwrap(items.first)
        edit(&item)
        run["cases"] = [item]
        return try CheckedJSON.decode(ObservationRun.self, from: JSONSerialization.data(withJSONObject: run))
    }

    private func select(_ selector: String = "DepthRegion > PlaneGate") throws -> Binding.Report {
        let bytes = try Data(contentsOf: root.appendingPathComponent("pin.json"))
        let pin = try CheckedJSON.decode(Binding.self, from: bytes)
        return try Binding(selector: selector, hc: pin.hc, hcs: pin.hcs, swift: pin.swift).check(in: root)
    }

    private func measure(_ edit: (inout [String: Any]) -> Void) throws -> CaseMeasurement {
        let report = try fixture(edit).measure(at: select())
        return try XCTUnwrap(report.measurements.first)
    }

    func testReplayPreservesIdentityThroughEqualCounts() throws {
        let run = try fixture()
        let report = try run.measure(at: select())
        let item = try XCTUnwrap(report.measurements.first)
        XCTAssertEqual(item.before?.covered, ["A", "B", "C"])
        XCTAssertEqual(item.after?.covered, ["B", "C", "D"])
        XCTAssertEqual(item.lost, ["A"])
        XCTAssertEqual(item.gained, ["D"])
        XCTAssertEqual(item.loss, .fraction(1, 3))
        XCTAssertEqual(item.backgroundRemoval, .fraction(1, 2))
        XCTAssertEqual(report.run.cases.first?.origin, .reconstructed)
        XCTAssertNil(report.run.cases.first?.invocation)
        XCTAssertEqual(report.admission, "not_evaluated")
        let child = try select("PlaneGate > Residual")
        XCTAssertEqual(child.declaration, report.selection.declaration)
        XCTAssertThrowsError(try run.measure(at: child))
    }

    func testChangedMapStopsMeasurementWithOriginalPin() throws {
        let scratch = ProcessInfo.processInfo.environment["SPECLINK_TEST_TMPDIR"]
            .map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileManager.default.temporaryDirectory
        let copy = scratch.appendingPathComponent(UUID().uuidString)
        try FileManager.default.copyItem(at: root, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let arguments = ["ArchitectureBinding", copy.path, copy.appendingPathComponent("pin.json").path,
                         copy.appendingPathComponent("observations.json").path]
        XCTAssertFalse(try execute(arguments).isEmpty)
        let map = copy.appendingPathComponent("map.hc")
        let original = try Data(contentsOf: map)
        try (original + Data([10])).write(to: map)
        XCTAssertThrowsError(try execute(arguments)) { error in
            XCTAssertTrue(String(describing: error).contains("stale hc"), "\(error)")
        }
    }

    func testDirectRequiresBothReferences() throws {
        let report = try fixture {
            $0["origin"] = "direct"
            $0["operation"] = "run-op"
            $0["invocation"] = "case-hit"
        }.measure(at: select())
        let item = try XCTUnwrap(report.run.cases.first)
        let reading = try XCTUnwrap(report.measurements.first)
        XCTAssertEqual(item.origin, .direct)
        XCTAssertEqual(item.caseID, reading.caseID)
        XCTAssertEqual(reading.before?.points, item.before?.count)
        XCTAssertEqual(reading.after?.points, item.after?.count)
        XCTAssertEqual(report.run.runID, "synthetic-run")
        XCTAssertEqual(report.run.beforeBoundary, "candidate points")
        XCTAssertEqual(report.run.afterBoundary, "accepted points")
        XCTAssertEqual(item.operation, "run-op")
        XCTAssertEqual(item.invocation, "case-hit")
        for key in ["operation", "invocation"] {
            XCTAssertThrowsError(try measure {
                $0["origin"] = "direct"
                $0[key] = "only-one"
            })
            XCTAssertThrowsError(try measure { $0[key] = "unexpected" })
        }
    }

    func testDuplicateAndUnmatchedDoNotImplyBackground() throws {
        let result = try measure {
            $0["before"] = [["pointID": "1", "endID": "A"], ["pointID": "2", "endID": "A"], ["pointID": "3"]]
            $0["after"] = [["pointID": "1", "endID": "A"]]
            $0["backgroundIDs"] = nil
        }
        XCTAssertEqual(result.before?.covered, ["A"])
        XCTAssertEqual(result.after?.covered, ["A"])
        XCTAssertEqual(result.before?.duplicates, 1)
        XCTAssertEqual(result.before?.unmatched, 1)
        XCTAssertEqual(result.loss, .fraction(0, 1))
        XCTAssertEqual(result.backgroundRemoval, .missingLabels)
    }

    func testOnlyExplicitLabelsCountEvenWhenMatchingIsWrong() throws {
        let partial = try measure {
            $0["before"] = [["pointID": "5"], ["pointID": "6"], ["pointID": "8"]]
            $0["after"] = [["pointID": "5"]]
        }
        XCTAssertEqual(partial.loss, .zeroDenominator)
        XCTAssertEqual(partial.backgroundRemoval, .fraction(1, 2))
        XCTAssertEqual(partial.removedBackground, ["6"])
        let falseMatch = try measure { $0["backgroundIDs"] = ["1"] }
        XCTAssertEqual(falseMatch.backgroundRemoval, .fraction(1, 1))
        XCTAssertThrowsError(try measure { $0["backgroundIDs"] = ["7"] })
        XCTAssertThrowsError(try measure { $0["backgroundIDs"] = ["5", "5"] })
    }

    func testMissingAndEmptyBoundaries() throws {
        let noEntry = try measure { $0["before"] = nil }
        XCTAssertNil(noEntry.before)
        XCTAssertEqual(noEntry.after?.points, 4)
        XCTAssertEqual(noEntry.backgroundRemoval, .missingBoundary)
        let entry = [["pointID": "1", "endID": "A"]]
        let noExit = try measure {
            $0["before"] = entry
            $0["after"] = nil
            $0["backgroundIDs"] = []
        }
        XCTAssertEqual(noExit.before?.covered, ["A"])
        XCTAssertNil(noExit.after)
        XCTAssertNil(noExit.lost)
        XCTAssertEqual(noExit.loss, .missingBoundary)
        XCTAssertEqual(noExit.backgroundRemoval, .missingBoundary)
        let empty = try measure {
            $0["before"] = entry
            $0["after"] = []
            $0["backgroundIDs"] = []
        }
        XCTAssertEqual(empty.after?.points, 0)
        XCTAssertEqual(empty.lost, ["A"])
        XCTAssertEqual(empty.loss, .fraction(1, 1))
        XCTAssertEqual(empty.backgroundRemoval, .zeroDenominator)
    }

    func testRefuseInconsistentInput() throws {
        XCTAssertThrowsError(try measure { $0["inputDigest"] = "unchecked" })
        XCTAssertThrowsError(try measure { $0["annotationDigest"] = "" })
        XCTAssertThrowsError(try measure { $0["before"] = [["pointID": "1"], ["pointID": "1"]] })
        XCTAssertThrowsError(try measure { $0["after"] = [["pointID": "2", "endID": "A"]] })
    }
}
