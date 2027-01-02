import Foundation
import Testing
@testable import ScenarioProjection

struct ScenarioGeneratorTests {
    private var manifest: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("SpecScenarios.json")
    }

    private func inputs() throws -> [Data] {
        let files = try Projection.inputs(configuration: manifest)
        let loaded = try files.map(readFile)
        return [loaded[4], loaded[1], loaded[2], loaded[5], loaded[6], loaded[7], loaded[3]]
    }

    private func project(_ data: [Data], manifest raw: Data? = nil) throws -> Projection {
        guard let raw else {
            return try Projection.explicit(configuration: manifest, inputs: Array(data.prefix(6)), declaration: data[6])
        }
        return try Projection.build(config: Configuration.load(raw),
                                    data: [data[1], data[2], data[6], data[0], data[3], data[4], data[5]])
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
        let raw = try readFile(manifest)
        for element in ["play", "select"] {
            let changed = try changing(raw, #""element": "resume""#, "\"element\": \"\(element)\"")
            #expect(throws: Invalid.self) {
                try project(files, manifest: changed)
            }
        }
    }

    @Test func resumeProfileCannotDrift() throws {
        let data = try inputs()
        for value in ["player.resume.preserves-position", "resume-position", "present", "Resume", "forwarded",
                      "VideoDevice", "Player", "resume"] {
            var copy = data
            copy[5] = try changing(data[5], "\"\(value)\"", "\"\(value)Other\"")
            #expect(throws: (any Error).self) { try project(copy) }
        }
    }

    @Test func forwardedCommandRequiresTheReviewedSiteAndDevice() throws {
        let data = try inputs()
        let raw = try readFile(manifest)
        for (before, after) in [("ResumePosition.perform", "ResumePosition.other"),
                                ("ResumePosition", "OtherPosition"), ("forwarded", "custom")] {
            let changed = try changing(raw, before, after)
            #expect(throws: Invalid.self) {
                try project(data, manifest: changed)
            }
        }
        for (before, after) in [("class VideoDevice", "class OtherDevice"), ("func perform(", "func replaced("),
                                ("class VideoDevice: OutcomeDevice", "class VideoDevice: OtherDevice"),
                                ("struct VideoRequest:", "struct Resume {}\nstruct VideoRequest:"),
                                ("struct VideoRequest:", "@SpecObject(ResumePosition.perform)\nstruct VideoRequest:")] {
            let source = try changing(data[6], before, after)
            let changed = try changing(raw, digest(data[6]), digest(source))
            #expect(throws: Invalid.self) {
                var copy = data
                copy[6] = source
                _ = try project(copy, manifest: changed)
            }
        }
    }

    @Test func authoredCommandNeedsItsOwnMarkerForCustomAndLegacyContracts() throws {
        var data = try inputs()
        let adapter = data[6]
        let declaration = Data("""
        @SpecObject(ResumePosition.perform)
        struct Resume {
            func callAsFunction(_ request: VideoRequest) throws -> PlaybackReceipt {
                try deps.device.perform(request)
            }
        }
        """.utf8)
        let raw = try readFile(manifest)
        let authored = try changing(raw, digest(adapter), digest(declaration))
        let custom = try changing(authored, "forwarded", "custom")
        var rules = try #require(JSONSerialization.jsonObject(with: data[5]) as? [[String: Any]])
        let index = try #require(rules.firstIndex { $0["profile"] as? String == "resume" })
        rules[index]["command"] = "custom"
        data[5] = try JSONSerialization.data(withJSONObject: rules)
        #expect(throws: Invalid.self) { try project(data, manifest: try changing(raw, "forwarded", "custom")) }
        data[6] = declaration
        #expect(try project(data, manifest: custom).owner == "Resume")

        // A source and manifest can agree with each other but disagree with the emitted entry.
        let other = try changing(declaration, "ResumePosition.perform", "ResumePosition.other")
        let redirected = try changing(authored, "ResumePosition.perform", "ResumePosition.other")
        let repinned = try changing(redirected, digest(declaration), digest(other))
        data[6] = other
        let otherSite = try changing(repinned, "forwarded", "custom")
        #expect(throws: Invalid.self) { try project(data, manifest: otherSite) }
        data[6] = declaration

        // A pre-command contract selected an authored declaration, even with compact pins.
        let legacy = try changing(authored, #""command": "forwarded","#, "")
        for index in rules.indices { rules[index].removeValue(forKey: "command") }
        data[5] = try JSONSerialization.data(withJSONObject: rules)
        #expect(try project(data, manifest: legacy).owner == "Resume")
        data[6] = other
        let oldSite = try changing(repinned, #""command": "forwarded","#, "")
        #expect(try project(data, manifest: oldSite).site == "ResumePosition.other")
        data[6] = adapter
        #expect(throws: Invalid.self) { try project(data, manifest: try changing(legacy, digest(declaration), digest(adapter))) }
        data[6] = declaration
        var rows = try JSONDecoder().decode([[String: String]].self, from: data[4])
        let selected = try #require(rows.firstIndex { $0["profile"] == "resume" })
        for field in ["criterion", "binding", "probe", "owner", "device", "host", "member", "shape"] {
            rows[selected][field] = try #require(rules[index][field] as? String)
        }
        data[4] = try JSONEncoder().encode(rows)
        #expect(try project(data, manifest: legacy).owner == "Resume")
        #expect(throws: Invalid.self) { try project(data, manifest: raw) }
        rows[selected]["member"] = "play"
        data[4] = try JSONEncoder().encode(rows)
        #expect(throws: Invalid.self) { try project(data, manifest: legacy) }
    }

    @Test func onlyDigestPinsMaySelectForwardedCommands() throws {
        var data = try inputs()
        let rows = try JSONDecoder().decode([[String: String]].self, from: data[4])
        let pins = rows.map { $0.filter { ["profile", "passportDigest"].contains($0.key) } }
        data[4] = try JSONEncoder().encode(pins)
        let compact = try project(data)
        #expect(compact.namespace == "ResumePosition")
        for field in ["host", "owner", "member", "device", "command", "unknown"] {
            var changed = pins
            let index = try #require(changed.firstIndex { $0["profile"] == compact.profile })
            changed[index][field] = "Injected"
            data[4] = try JSONEncoder().encode(changed)
            #expect(throws: (any Error).self) { try project(data) }
        }
    }
}
