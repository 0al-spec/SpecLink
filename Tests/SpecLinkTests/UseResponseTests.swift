import Foundation
@testable import SpecEvidence
import Testing

private final class Recorder: UseResponse {
    var received: [UseReport] = []

    func consistent(_ report: UseReport) -> String { record(report, "consistent") }
    func inconsistent(_ report: UseReport) -> String { record(report, "inconsistent") }
    func missingEvidence(_ report: UseReport) -> String { record(report, "missing_evidence") }
    func stale(_ report: UseReport) -> String { record(report, "stale") }
    func unsupported(_ report: UseReport) -> String { record(report, "unsupported") }

    private func record(_ report: UseReport, _ label: String) -> String {
        received.append(report)
        return label
    }
}

@Test
func everyFindingCombinationSelectsOneResponseWithTheCompleteReport() throws {
    let context = try PromptFixture.synthetic().report().context
    let priority: [(UseFinding.Reason, String)] = [
        (.mismatch, "inconsistent"), (.missingFile, "missing_evidence"),
        (.unsupportedProfile, "unsupported"), (.staleRefusal, "stale")
    ]
    for mask in 0..<16 {
        let selected = priority.indices.filter { mask & (1 << $0) != 0 }
        let expected = selected.map { priority[$0].1 }.first ?? "consistent"
        let issues = selected.map { UseFinding(.output, 3, priority[$0].0) }
        for order in [issues, Array(issues.reversed())] {
            let report = UseReport(context: context, events: [], lastObserved: .output, findings: order)
            let recorder = Recorder()
            let response = report.respond(using: recorder)
            #expect(response == expected)
            #expect(recorder.received == [report])
            #expect(report.findings == order)
            #expect(report.status.rawValue == expected)
            #expect(try JSONEncoder().encode(report.status) == JSONEncoder().encode(expected))
        }
    }
}

@Test
func eachReasonKeepsItsWireIdentityAndContributesToMixedReports() throws {
    typealias Reason = UseFinding.Reason
    let cases: [(Reason, String, UseReport.Status)] = [
        (.missingEvent, "missing_event", .missingEvidence),
        (.missingField, "missing_field", .missingEvidence),
        (.missingFile, "missing_file", .missingEvidence),
        (.mismatch, "mismatch", .inconsistent),
        (.invalidValue, "invalid_value", .inconsistent),
        (.brokenLink, "broken_link", .inconsistent),
        (.leakedOutput, "leaked_output", .inconsistent),
        (.staleRefusal, "stale_refusal", .stale),
        (.unsupportedProfile, "unsupported_profile", .unsupported)
    ]
    #expect(Set(cases.map { $0.0 }).count == cases.count)
    let encoder = JSONEncoder()
    for (reason, name, _) in cases {
        #expect(reason.rawValue == name)
        #expect(try encoder.encode(reason) == encoder.encode(name))
    }

    // Test aggregation independently of which findings a particular profile emits.
    let context = try PromptFixture.synthetic().report().context
    let priority: [UseReport.Status] = [.inconsistent, .missingEvidence, .unsupported, .stale]
    for mask in 0..<(1 << cases.count) {
        let selected = cases.indices.filter { mask & (1 << $0) != 0 }.map { cases[$0] }
        let expected = priority.first { selected.map { $0.2 }.contains($0) } ?? .consistent
        let issues = selected.map { UseFinding(.output, 3, $0.0) }
        for order in [issues, Array(issues.reversed())] {
            let report = UseReport(context: context, events: [], lastObserved: .output, findings: order)
            #expect(report.status == expected, "mask \(mask)")
            #expect(report.findings == order)
        }
    }
}
