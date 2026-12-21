import CatalogModel
import Foundation
@testable import SpecEvidence
import Testing

@Test
func staleRequiresAPositiveRefusalAndRetainedEmptyBytes() throws {
    let state = String(repeating: "a", count: 64)
    let changed = String(repeating: "b", count: 64)
    let bytes = try JSONSerialization.data(withJSONObject: [
        "exit_code": 2, "stderr": "Dry-run selection failed: stale_preview\n", "final_state_sha256": changed
    ])
    let end = try RecordedTerminal(bytes, initialState: state)
    func findings(_ file: any PromptOutput, declared: Data, disposition: String = "stale_preview") -> [UseFinding] {
        let record = UseComparison([
            "disposition": disposition, "exit_code": "2", "final_state_sha256": changed,
            "stdout_bytes": String(declared.count),
            "stdout_sha256": String(Catalog.sha256(declared).dropFirst(7))
        ], .output, sequence: 3)
        return end.assess(record, stdout: file, for: .receipt)
    }
    let empty = RetainedOutput(bytes: Data())
    #expect(findings(empty, declared: Data()).map(\.reason) == [.staleRefusal])
    #expect(findings(MissingOutput(), declared: Data()).map(\.reason) == [.missingFile])
    #expect(findings(empty, declared: Data(), disposition: "emitted").map(\.reason) == [.mismatch])
    let leak = Data("private output".utf8)
    let leaked = findings(RetainedOutput(bytes: leak), declared: leak)
    #expect(leaked.first?.reason == .leakedOutput)
    #expect(!leaked.contains { $0.reason == .staleRefusal })
    let gap = findings(MissingOutput(), declared: leak)
    #expect(gap.contains { $0.reason == .missingFile } && gap.contains { $0.reason == .mismatch })
    let missing = MissingTerminal().withoutPublication(empty)
    #expect(missing.map(\.reason) == [.missingFile])
    #expect(!String(decoding: try JSONEncoder().encode(leaked), as: UTF8.self).contains("private output"))
}

/// Replay every subset of the three linked events and the two retained files
/// for an emission and a refusal. Missing evidence cannot prove either outcome.
@Test(arguments: [false, true])
func onlyCompletePromptEvidenceEstablishesAnOutcome(stateChanged: Bool) throws {
    var source = try PromptFixture.synthetic()
    if stateChanged {
        let final = String(repeating: "b", count: 64)
        source.terminal = .retained(try JSONSerialization.data(withJSONObject: [
            "exit_code": 2, "stderr": "Dry-run selection failed: stale_preview\n", "final_state_sha256": final
        ]))
        try source.change(2, "final_state_sha256", final)
        try source.change(2, "disposition", "stale_preview")
        try source.change(2, "exit_code", "2")
        try source.publish("")
    }

    for mask in 0..<32 {
        var sample = source
        sample.events = source.events.enumerated().compactMap { index, event in
            mask & (1 << index) == 0 ? event : nil
        }
        if mask & 8 != 0 { sample.terminal = .missing }
        if mask & 16 != 0 { sample.stdout = .missing }
        let report = try sample.report()
        let complete: UseReport.Status = stateChanged ? .stale : .consistent
        #expect(report.status == (mask == 0 ? complete : .missingEvidence), "omitted bits: \(mask)")
        #expect(report.findings.count == max(mask.nonzeroBitCount, stateChanged ? 1 : 0))
    }
}
