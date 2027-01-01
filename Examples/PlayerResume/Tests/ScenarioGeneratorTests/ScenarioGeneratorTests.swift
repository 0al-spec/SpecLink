import Foundation
import Testing
@testable import ScenarioProjection

struct ScenarioGeneratorTests {
    private func inputs() throws -> [Data] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // ScenarioGeneratorTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // PlayerResume
            .deletingLastPathComponent() // Examples
            .deletingLastPathComponent()
        let configuration = root.appendingPathComponent("Examples/PlayerResume/SpecScenarios.json")
        let files = try Projection.inputs(configuration: configuration)
        let loaded = try files.map(readFile)
        return [loaded[4], loaded[1], loaded[2], loaded[5], loaded[6], loaded[7], loaded[3]]
    }

    private func project(_ data: [Data]) throws -> Projection {
        let config = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("SpecScenarios.json")
        return try Projection.explicit(configuration: config, inputs: Array(data.prefix(6)), declaration: data[6])
    }

    private func changing(_ data: Data, _ before: String, _ after: String) throws -> Data {
        let range = try #require(data.range(of: Data(before.utf8)))
        var changed = data
        changed.replaceSubrange(range, with: Data(after.utf8))
        return changed
    }

    @Test func checkedProjectionKeepsBothAddresses() throws {
        let data = try inputs()
        let result = try project(data)
        #expect(result.scenarios.count == 12)
        let regression = try #require(result.scenarios.first { $0.key == "ResumePosition.scenarios.regression" })
        #expect(regression.id == "SPECLINK-RESUME-0052-REGRESSION")
        #expect(regression.acceptance == "/acceptance/1")
        #expect(result.criterionPointer == "/acceptance/0")
        #expect(regression.criteria == [result.criterion])
        #expect(regression.cases == ["reference", "regression", "wrong-video"])
        #expect(result.source == (try project(data)).source)
    }

    @Test func staleSources() throws {
        for index in [1, 2, 3, 6] {
            var data = try inputs()
            data[index].append(0x0A)
            #expect(throws: (any Error).self) { try project(data) }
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
            #expect(throws: (any Error).self) { try project(copy) }
        }
    }

    @Test func changedIdentityAfterRepinning() throws {
        var data = try inputs()
        let prior = digest(data[1])
        // Change both declarations to a distinct ID that would shadow the existing unknown key.
        data[1] = try changing(data[1], "SPECLINK-RESUME-0052-KNOWN", "OTHER-GROUP-UNKNOWN")
        data[0] = try changing(data[0], "SPECLINK-RESUME-0052-KNOWN", "OTHER-GROUP-UNKNOWN")
        data[0] = try changing(data[0], prior, digest(data[1]))
        #expect(throws: (any Error).self) { try project(data) }
    }

    @Test func outcomeElementMustSelectTheEntry() throws {
        let files = try inputs()
        let configuration = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("SpecScenarios.json")
        let raw = try readFile(configuration)
        for element in ["play", "select"] {
            let changed = try changing(raw, #""element": "resume""#, "\"element\": \"\(element)\"")
            #expect(throws: Invalid.self) {
                try Projection.build(config: Configuration.load(changed),
                                     data: [files[1], files[2], files[6], files[0], files[3], files[4], files[5]])
            }
        }
    }

    @Test func resumeProfileCannotDrift() throws {
        let data = try inputs()
        for value in ["player.resume.preserves-position", "resume-position", "present", "Resume",
                      "VideoDevice", "Player", "resume"] {
            var copy = data
            copy[5] = try changing(data[5], "\"\(value)\"", "\"\(value)Other\"")
            #expect(throws: (any Error).self) { try project(copy) }
        }
    }

    @Test func pinOnlySelectionOrCompleteAdapter() throws {
        var data = try inputs()
        let rows = try JSONDecoder().decode([[String: String]].self, from: data[4])
        let pins = rows.map { $0.filter { ["profile", "passportDigest"].contains($0.key) } }
        data[4] = try JSONEncoder().encode(pins)
        let compact = try project(data)
        #expect(compact.namespace == "ResumePosition")
        for field in ["host", "owner", "member", "device", "unknown"] {
            var changed = pins
            let index = try #require(changed.firstIndex { $0["profile"] == compact.profile })
            changed[index][field] = "Injected"
            data[4] = try JSONEncoder().encode(changed)
            #expect(throws: (any Error).self) { try project(data) }
        }
    }
}
