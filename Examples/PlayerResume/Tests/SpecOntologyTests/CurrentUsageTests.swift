import Foundation
import Testing
@testable import SpecOntology

struct CurrentUsageTests {
    // Only the direct source shape matters here. Keep mutations independent of client formatting.
    private func fixture(first: String = "normal", second: String = "restart", subject: String = "PlaybackBridge.first(report)",
                         extra: String = "") -> String {
        """
        @main struct Current {
            static func main() throws {
                let normal = try PlaybackBridge.resume(clip, apiMS: 42_000)
                let restart = try PlaybackBridge.resume(clip, apiMS: 42_000, mode: .regression)
                let other = try legacy(clip)
                try show("normal", \(first))
                try show("restart", \(second))
            }

            static func show(_ name: String, _ attempt: Attempt) {
                let (report, request) = attempt
                _ = PlaybackBridge.first(report)
                // switch PlaybackBridge.first(report)
                \(extra)
                switch \(subject) {
                case .unobserved: break
                case .observed: break
                }
            }
        }
        """
    }

    private func verify(_ source: String, _ role: Role) throws -> Binding {
        let usage = try CurrentUsage(Data(source.utf8))
        var row = Binding(address: role.rawValue, function: "", expected: role.expected)
        do {
            try usage.require(role, in: &row)
            row.state = .matched
        } catch Bridge.Problem.unsupported(let detail) {
            row.state = .unresolved
            row.diagnostic = detail
        } catch {
            row.diagnostic = String(describing: error)
        }
        return row
    }

    @Test func liveAdapterCalls() throws {
        let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Current.swift")
        let source = try String(contentsOf: path, encoding: .utf8)
        for role in Role.allCases {
            #expect(try verify(source, role).state == .matched)
            #expect(try verify(fixture(), role).state == .matched)
        }
    }

    @Test func bypassedPresentation() throws {
        let unrelated = fixture(extra: "switch name { default: break }")
        #expect(try verify(unrelated, .first).state == .matched)
        let competing = fixture(extra: "switch PlaybackBridge.first(report) { default: break }")
        #expect(try verify(competing, .first).state == .gap)
        #expect(try verify(fixture(subject: "helper(report)"), .first).state == .unresolved)
        for subject in ["report.first", "PlaybackBridge.first(other)"] {
            let source = fixture(subject: subject)
            let row = try verify(source, .first)
            #expect(row.state == .gap)
            #expect(row.function.hasSuffix("Current.swift#Current.show"))
            #expect(row.line != nil && row.diagnostic?.contains("PlaybackBridge.first") == true)
            #expect(try verify(source, .resume).state == .matched)
        }
    }

    @Test func unusedResumption() throws {
        for source in [fixture(first: "other"), fixture(second: "other"), fixture(first: "other", second: "other")] {
            let row = try verify(source, .resume)
            #expect(row.state == .gap)
            #expect(row.function.hasSuffix("Current.swift#Current.main"))
            #expect(row.line != nil && row.diagnostic?.contains("PlaybackBridge.resume") == true)
            #expect(try verify(source, .first).state == .matched)
        }
    }
}
