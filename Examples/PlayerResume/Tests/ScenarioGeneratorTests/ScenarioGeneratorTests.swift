import Foundation
import Testing
@testable import ScenarioGenerator

struct ScenarioGeneratorTests {
    private func inputs() throws -> [Data] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // ScenarioGeneratorTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // PlayerResume
            .deletingLastPathComponent() // Examples
            .deletingLastPathComponent()
        return try ScenarioGenerator.inputs.map { try ScenarioGenerator.read(root.appendingPathComponent($0)) }
    }

    private func changing(_ data: Data, _ before: String, _ after: String) throws -> Data {
        let range = try #require(data.range(of: Data(before.utf8)))
        var changed = data
        changed.replaceSubrange(range, with: Data(after.utf8))
        return changed
    }

    @Test func checkedProjectionKeepsBothAddresses() throws {
        let data = try inputs()
        let result = try Projection.load(data)
        #expect(result.scenarios.count == 12)
        let regression = try #require(result.scenarios.first { $0.key == "ResumePosition.scenarios.regression" })
        #expect(regression.id == "SPECLINK-RESUME-0052-REGRESSION")
        #expect(regression.acceptance == "/acceptance/1")
        #expect(result.criterionPointer == "/acceptance/0")
        #expect(regression.criteria == [result.criterion])
        #expect(regression.cases == ["reference", "regression", "wrong-video"])
        #expect(result.source == (try Projection.load(data)).source)
    }

    @Test func staleSources() throws {
        for index in 1...3 {
            var data = try inputs()
            data[index].append(0x0A)
            #expect(throws: Invalid.self) { try Projection.load(data) }
        }
    }

    @Test func duplicateAndForeignReferences() throws {
        let data = try inputs()
        for (before, after) in [
            ("-KNOWN\"", "-UNKNOWN\""),
            ("-REGRESSION\"", "-UNRECOGNIZED\""),
            ("\"reference\", \"regression\"", "\"regression\", \"regression\""),
            ("\"reference\", \"regression\"", "\"new-session\", \"regression\""),
            ("\"/acceptance/1\"", "\"/acceptance/0\""),
            ("\"schemaVersion\":", "\"schemaVersion\":1,\"schemaVersion\":")
        ] {
            var copy = data
            copy[0] = try changing(data[0], before, after)
            #expect(throws: Invalid.self) { try Projection.load(copy) }
        }
    }

    @Test func changedIdentityAfterRepinning() throws {
        var data = try inputs()
        let prior = digest(data[1])
        // Change both declarations to a distinct ID that would shadow the existing unknown key.
        data[1] = try changing(data[1], "SPECLINK-RESUME-0052-KNOWN", "OTHER-GROUP-UNKNOWN")
        data[0] = try changing(data[0], "SPECLINK-RESUME-0052-KNOWN", "OTHER-GROUP-UNKNOWN")
        data[0] = try changing(data[0], prior, digest(data[1]))
        #expect(throws: Invalid.self) { try Projection.load(data) }
    }

    @Test func resumeProfileCannotDrift() throws {
        let data = try inputs()
        for value in ["player.resume.preserves-position", "resume-position", "present", "Resume",
                      "VideoDevice", "Player", "resume"] {
            var copy = data
            copy[5] = try changing(data[5], "\"\(value)\"", "\"\(value)Other\"")
            #expect(throws: Invalid.self) { try Projection.load(copy) }
        }
    }

    @Test func pinOnlySelectionOrCompleteAdapter() throws {
        var data = try inputs()
        let rows = try JSONDecoder().decode([[String: String]].self, from: data[4])
        let pins = rows.map { $0.filter { ["profile", "passportDigest"].contains($0.key) } }
        data[4] = try JSONEncoder().encode(pins)
        let compact = try Projection.load(data)
        #expect(compact.namespace == "ResumePosition")
        for field in ["host", "owner", "member", "device", "unknown"] {
            var changed = pins
            let index = try #require(changed.firstIndex { $0["profile"] == compact.profile })
            changed[index][field] = "Injected"
            data[4] = try JSONEncoder().encode(changed)
            #expect(throws: Invalid.self) { try Projection.load(data) }
        }
    }
}
