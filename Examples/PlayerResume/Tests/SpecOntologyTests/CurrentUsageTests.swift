import Foundation
import Testing
@testable import SpecOntology

struct CurrentUsageTests {
    // Only the direct source shape matters here. Keep mutations independent of client formatting.
    private func fixture(first: String = "normal", second: String = "restart", subject: String = "PlaybackBridge.first(report)",
                         extra: String = "", restart: String? = nil, after: String = "") -> String {
        let display = restart ?? "try show(\"restart\", \(second))"
        return """
        @main struct Current {
            static func main() throws {
                let normal = try PlaybackBridge.resume(clip, apiMS: 42_000)
                let restart = try PlaybackBridge.resume(clip, apiMS: 42_000, mode: .regression)
                let other = try legacy(clip)
                try show("normal", \(first))
                \(display)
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
                \(after)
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
        let nested = fixture(extra: "if enabled { switch report.first { default: break } }")
        let hidden = try verify(nested, .first)
        #expect(hidden.state == .unresolved)
        #expect(hidden.line == 14)
        for (duplicate, line) in [
            ("let (_, otherRequest) = attempt; switch report.first { default: print(otherRequest.object.id) }", 19),
            ("let (otherReport, _) = attempt; switch report.first { default: break }", 19),
            ("let (otherReport, _) = attempt; switch otherReport.first { default: break }", 19),
            ("if enabled {\nlet (otherReport, _) = attempt\nswitch otherReport.first { default: break }\n}", 20)
        ] {
            let row = try verify(fixture(after: duplicate), .first)
            #expect(row.state == .unresolved, "\(duplicate): \(row)")
            #expect(row.line == line)
            #expect(row.diagnostic?.contains("attempt") == true)
        }
        let independent = fixture(after: "let (otherReport, _) = other; switch otherReport.first { default: break }")
        #expect(try verify(independent, .first).state == .matched)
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
        let nested = [
            "do { try show(\"restart\", other) }",
            "if enabled { try Self.show(\"restart\", other) }",
            "let f = { try Current.show(\"restart\", other) }",
            "#if DEBUG\ntry show(\"restart\", other)\n#endif"
        ]
        for display in nested {
            let row = try verify(fixture(restart: display), .resume)
            #expect(row.state == .unresolved, "\(display): \(row)")
            #expect(row.line == (display.hasPrefix("#") ? 8 : 7))
        }
        for receiver in ["Self", "Current"] {
            let valid = fixture(restart: "try \(receiver).show(\"restart\", restart)")
            #expect(try verify(valid, .resume).state == .matched)
            let invalid = fixture(restart: "try \(receiver).show(\"restart\", other)")
            #expect(try verify(invalid, .resume).state == .gap)
        }
        let unrelated = fixture(restart: "do { try other.show(\"restart\", other) } // show(\"restart\", other)")
        #expect(try verify(unrelated, .resume).state == .matched)
        for source in [fixture(first: "other"), fixture(second: "other"), fixture(first: "other", second: "other")] {
            let row = try verify(source, .resume)
            #expect(row.state == .gap)
            #expect(row.function.hasSuffix("Current.swift#Current.main"))
            #expect(row.line != nil && row.diagnostic?.contains("PlaybackBridge.resume") == true)
            #expect(try verify(source, .first).state == .matched)
        }
    }
}
