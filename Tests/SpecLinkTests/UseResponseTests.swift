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
